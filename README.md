# Attestor Node Guide

This guide explains how to deploy the Primus Network Attestor Node using TEE (provided
by [Phala](https://cloud.phala.network/dashboard)) in production environments.

### 1. Supported Chains

| Chain                 | ChainId | Task Contract Address                      | Support | 
|-----------------------|---------|--------------------------------------------|---------|
| base-mainnet          | 8453    | 0x151cb5eD5D10A42B607bB172B27BDF6F884b9707 | ✅       |
| base-sepolia          | 84532   | 0xC02234058caEaA9416506eABf6Ef3122fCA939E8 | ✅       |
| hashkey-chain-testnet | 133     | 0x6588a24D34C881cF10c8DA77e282f6E1fBc262C7 | ✅       |
| hashkey-chain-mainnet | 177     | 0x1c5D0d5e0a3e0a5c9B0cDcF5C25A892281e4cd04 | ✅       |
| ink-mainnet           | 57073     | 0xCE7cefB3B5A7eB44B59F60327A53c9Ce53B0afdE | ✅       |

### 2. Deploy the Node using TEE

#### 2.1 Register a Phala Account

1. If you don't have a Phala account, you can register one [here](https://cloud.phala.network/register).

#### 2.2 Deploy the Node

##### 1. Visit the [deployment template](https://cloud.phala.network/templates/primus-attestor-node) and click
`Deploy` button.

![](images/template_deploy_start.png)

##### 2. Please fill in the required fields:

- **Name**: This node's name.
- **docker-compose.yml**: You can find the `docker-compose.yml` file [here](./docker-compose.yaml). Please paste it into the `docker-compose.yml` field.
- **KMS Provider**: Only supports `Base`
- **Node**: `prod9`
- **Instance Type**: Use `Large TDX Instance(4 vCPU, 8 GB)`
- **Storage**: Larger than `20 GB`
- **Operating System**: `dstack-0.5.4.1`
- **Encrypted Secrets**: Please set:
    - `PRIVATE_KEY`. `PRIVATE_KEY` should start with `0x`. `PRIVATE_KEY`
      acts as the owner of the node, used to report results, and will also be used
      to [register the node](#3-register-the-node). Compose passes this secret only to `attestor-node`.
    - `NETWORK_CHAINS`: A **compressed single-line JSON string** (no line breaks). Each element has `rpcUrl`, `taskContractAddress`, and `chainId` — see [Supported Chains](#1-supported-chains).

      **Example value to paste:**
      > Here is an example for base mainnet
      ```jsonk
      [{"rpcUrl":"https://mainnet.base.org","taskContractAddress":"0x151cb5eD5D10A42B607bB172B27BDF6F884b9707","chainId":8453}]
      ```

      If you edit in expanded form, use this [tool](https://it-tools.tech/json-minify) to minify before pasting.
    - `IMAGE_TAG`: Use a published image tag that includes the one-shot DStack key CLI in `attestor-node` and Bearer token authentication in both attestor services. The same tag is used for all Primus images.
    - `REDIS_USERNAME`: Redis ACL username, for example `attestor`.
    - `REDIS_PASSWORD`: Redis ACL password. Generate a unique password with `openssl rand -hex 32` and use the same credentials for Redis and both attestor services.
    - `ATTESTOR_SERVICE_TOKEN`: Generate a separate token with `openssl rand -hex 32`. It is shared by `attestor-node` and `attestor-service`.

  At startup, `attestor-node` derives its signing key from `/var/run/dstack.sock` using an embedded CLI that exits as soon as the key is loaded. Redis requires the configured ACL username and password. Its application account cannot run administrative or dangerous commands such as `REPLICAOF`, `SLAVEOF`, `CONFIG`, and `FLUSHALL`. The default user is disabled when using a non-default username. Only the proxy publishes port `18080`. Redis and the internal services communicate over the Docker network. The `attestor-service` health check at `/` remains accessible through the proxy.

![](./images/deploy-parameters.png)


##### 3. Click `Deploy` to start the deployment process.

##### 4. If everything is successful, you will see four services: `redis`, `attestor-node`, `attestor-service`, and `attestor-proxy`.

##### 5. Click the `attestor-node` service to view the node's log. You will find the attestor's address in the log.
***Please save this address as you will need it when [registering the node](#3-register-the-node)***.

![](./images/attestor_address.png)

##### 6. Click the `Network` tab to check your `Network Information`.
***Please save this `endpoint`  for [registering the node](#3-register-the-node)***.

![](./images/endpoint.png)

##### 7. Copy the `endpoint` from step 7 to your browser and you will see the following information:

![](./images/endpoint-success.png)
If you see `Hi, PRIMUS NETWORK!`, it means you have successfully deployed the node.

#### 2.3 Deploy using local Docker Compose (optional)

For a local deployment with the DStack Socket available at `/var/run/dstack.sock`, set `PRIVATE_KEY`, `NETWORK_CHAINS`, `IMAGE_TAG`, `REDIS_USERNAME`, `REDIS_PASSWORD`, and `ATTESTOR_SERVICE_TOKEN` in the deployment environment or a private `.env` file. For a new deployment, generate random credentials and keep them for subsequent upgrades.

```bash
export REDIS_USERNAME=attestor
export REDIS_PASSWORD="$(openssl rand -hex 32)"
export ATTESTOR_SERVICE_TOKEN="$(openssl rand -hex 32)"
```

After configuring the remaining deployment variables, start or update the same deployment with:

```bash
./run.sh start
./run.sh update
```

The scripts validate the Compose configuration before starting or pulling images. On an existing deployment, update to compatible images together. `start` and `update` remove orphaned containers, including the former `dstack-provider` container. Remove `DSTACK_PROVIDER_TOKEN` from the deployment secrets and retain the service token and Redis password for subsequent restarts. Keep the same Phala application and DStack socket, and verify the attestor address after upgrading.

Check Redis authentication and ACL restrictions within the deployment:

```bash
docker compose exec redis redis-cli PING
# Expected: NOAUTH Authentication required.
docker compose exec redis redis-cli --user "$REDIS_USERNAME" --askpass PING
# Expected after entering the Redis password: PONG
docker compose exec redis redis-cli --user "$REDIS_USERNAME" --askpass CONFIG GET maxmemory
# Expected after entering the Redis password: NOPERM
```

### 3. Register the Node

> ***NOTE: Before managing a node, you must first contact the [primuslabs team](https://discord.gg/YxJftNRxhh) to have the
attestor added to the whitelist.***

#### 3.1 Prerequisites

Make sure Docker is installed on your system.

#### 3.2 Clone and Prepare

```bash
git clone https://github.com/primus-labs/primus-network-startup.git
cd primus-network-startup
chmod +x ./run.sh
```

#### 3.3 Set Environment Variables

Based on the chain where your node is located, run the following command:

```bash
umask 077
cp env_files/.env.base-mainnet .env
chmod 600 .env
```

Then set your private key, RPC URL, and other parameters:

> Here is an example for base mainnet
```bash
PRIVATE_KEY=0x
 # Rpc for base chain testnet
RPC=
NODE_CONTRACT_ADDRESS=0x9C1bb8197720d08dA6B9dab5704a406a24C97642
ATTESTOR_ADDRESS=
RECIPIENT_ADDRESS=
ATTESTOR_URLS=
NODE_META_URL=
```

1. **PRIVATE_KEY**: This private key owns the node and is the same as the [above](#2-please-fill-in-the-required-fields)
   while deploying the node. We recommend depositing 0.01 ETH(for base chain) to this address. If you set it as the `RECIPIENT_ADDRESS`
   below, it will automatically receive task fees. This ensures sufficient balance for reporting results. Otherwise, you
   must manually monitor and maintain the balance.
2. **RPC**: rpc for the chain.
3. **NODE_CONTRACT_ADDRESS**:  This is the address of the node contract. You can use the default value from
   `env_files/.env.base-mainnet`.
4. **ATTESTOR_ADDRESS**: Attestor's address to sign attestations, this address is from
   above [attestor-node](#5-click-the-attestor-node-service-to-view-the-nodes-log-you-will-find-the-attestors-address-in-the-log).
5. **RECIPIENT_ADDRESS**：Address to receive task fees. This address can be set to the node owner address corresponding
   to the PRIVATE_KEY above, or to any other address.
6. **ATTESTOR_URLS**: Attestor node domain names. This domain is
   from [endpoint above](#6-click-the-network-tab-to-check-your-network-information),
   and remove `https://`, just the domain name like:
   `dd26063786a0fccd8e4cc499374b4515d4df1e87-18080.dstack-base-prod9.phala.network`.If you have multiple URLs, separate
   them with commas.
7. **NODE_META_URL**: Attestor node metadata url. The metadata should be a JSON document containing the following
   fields:

```json
{
  "name": "Your node name",
  "description": "Introduce your node",
  "website": "Your website URL",
  "x": "https://x.com/<your_x_username>",
  "logo": ""
}
```

***MAKE SURE `NODE_META_URL` IS PUBLICLY ACCESSIBLE ON THE INTERNET.***

#### 3.4 Register the Node

> ***One chain per run***: Registration applies to **one chain only** (the chain determined by your current `.env` from step 3.3). If you need to register the node on **multiple chains**, repeat **3.3** (set environment variables for the next chain, e.g. `cp env_files/.env.<other-chain> .env` and fill in the values) and **3.4** (run `register`) for each chain.

```bash
sudo ./run.sh register
```

> If you want to unregister from the Primus network, run the following command:
>```bash
>sudo ./run.sh unregister
>```
> ***Please note***: Unregistering from the network means you will no longer receive any tasks and will not earn any
> income.

### 4. Optional SSL setup

To configure Nginx and obtain a certificate with Certbot, make sure the domain resolves to the node host and ports 80 and 443 are reachable, then run:

```bash
sudo ./run.sh cert <domain> <email>
```

The email address is required by Certbot for certificate notices.
