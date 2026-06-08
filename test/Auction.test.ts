import { expect } from "chai";
import { network } from "hardhat";

const { ethers } = await network.create();

describe("NFTAuctionMarket UUPS Tests", function () {
  let auctionMarket: any, nft: any, owner: any, user1: any;
  let ethUsdFeed: string;

  beforeEach(async function () {
    [owner, user1] = await ethers.getSigners();

    // Deploy mock Chainlink ETH/USD price feed (returns ~$3000/ETH)
    const mockFeed = await ethers.deployContract("MockV3Aggregator", [
      3000_00000000n, // $3000 with 8 decimals
    ]);
    ethUsdFeed = await mockFeed.getAddress();

    // Deploy MyNFT
    nft = await ethers.deployContract("MyNFT");

    // Deploy NFTAuctionMarket implementation
    const implementation = await ethers.deployContract("NFTAuctionMarket");

    // Encode the initialize call
    const initData = implementation.interface.encodeFunctionData("initialize", [
      ethUsdFeed,
    ]);

    // Deploy ERC1967 proxy pointing to implementation with init data
    const proxy = await ethers.deployContract("AuctionProxy", [
      await implementation.getAddress(),
      initData,
    ]);

    // Attach NFTAuctionMarket ABI to the proxy address
    auctionMarket = await ethers.getContractAt(
      "NFTAuctionMarket",
      await proxy.getAddress(),
    );

    await nft.mint(owner.address, "ipfs://test-uri");
    await nft.approve(auctionMarket.target, 1);
  });

  it("Should create an auction and accept bids", async function () {
    await auctionMarket.createAuction(nft.target, 1, 3600);
    await auctionMarket
      .connect(user1)
      .bid(1, { value: ethers.parseEther("0.1") });

    const auction = await auctionMarket.auctions(1);
    expect(auction.highestBid).to.equal(ethers.parseEther("0.1"));
    expect(auction.highestBidder).to.equal(user1.address);
  });

  it("Should correctly calculate ETH to USD via Chainlink", async function () {
    const usdValue = await auctionMarket.getEthToUsdValue(
      ethers.parseEther("1"),
    );
    // 1 ETH × $3000 (with 18 decimal precision) = $3000
    expect(usdValue).to.equal(ethers.parseEther("3000"));
  });
});
