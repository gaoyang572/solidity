import { network } from "hardhat";

const { ethers } = await network.create({ network: "sepolia" });

async function main() {
  const [deployer] = await ethers.getSigners();
  console.log("Deploying contracts with account:", deployer.address);
  console.log("Network: sepolia");

  // Sepolia 测试网上的 ETH/USD Chainlink 喂价合约地址
  const ETH_USD_FEED = "0x694AA1769357215DE4FAC081bf1f309aDC325306";

  // 1. 部署 NFTAuctionMarket 实现合约（implementation）
  const NFTAuctionMarket = await ethers.getContractFactory("NFTAuctionMarket");
  console.log("Deploying NFTAuctionMarket implementation...");
  const implementation = await NFTAuctionMarket.deploy();
  await implementation.waitForDeployment();
  const implementationAddress = await implementation.getAddress();
  console.log("NFTAuctionMarket implementation deployed to:", implementationAddress);

  // 2. 编码 initialize 调用数据（address _ethUsdFeed）
  const initData = NFTAuctionMarket.interface.encodeFunctionData("initialize", [ETH_USD_FEED]);

  // 3. 部署 ERC1967Proxy（AuctionProxy），指向实现合约并传入初始化数据
  const AuctionProxy = await ethers.getContractFactory("AuctionProxy");
  console.log("Deploying AuctionProxy...");
  const proxy = await AuctionProxy.deploy(implementationAddress, initData);
  await proxy.waitForDeployment();
  const proxyAddress = await proxy.getAddress();
  console.log("NFTAuctionMarket (Proxy) deployed to:", proxyAddress);

  // 4. 通过 Proxy 地址连接合约，验证部署
  const auctionMarket = NFTAuctionMarket.attach(proxyAddress);
  const owner = await auctionMarket.owner();
  console.log("Contract owner:", owner);
  console.log("Deployment complete!");
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
