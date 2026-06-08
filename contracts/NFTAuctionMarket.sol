// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import "@chainlink/contracts/src/v0.8/shared/interfaces/AggregatorV3Interface.sol";

contract NFTAuctionMarket is UUPSUpgradeable, OwnableUpgradeable {
    struct Auction {
        address seller;
        address nftContract;
        uint256 tokenId;
        uint256 highestBid;
        address highestBidder;
        uint256 endTime;
        bool active;
    }

    mapping(uint256 => Auction) public auctions;
    uint256 public auctionCounter;
    
    // Chainlink ETH/USD 喂价合约地址 (Sepolia 测试网)
    AggregatorV3Interface internal ethUsdPriceFeed; 

    event AuctionCreated(uint256 indexed auctionId, address seller, uint256 endTime);
    event BidPlaced(uint256 indexed auctionId, address bidder, uint256 amount);
    event AuctionEnded(uint256 indexed auctionId, address winner, uint256 amount);


    constructor() {
        _disableInitializers();
    }

    // 初始化函数，替代普通合约的 constructor
    function initialize(address _ethUsdFeed) public initializer {
        __Ownable_init();
        _transferOwnership(msg.sender);
        __UUPSUpgradeable_init();
        ethUsdPriceFeed = AggregatorV3Interface(_ethUsdFeed);
    }

    // 【核心】UUPS 升级授权函数
    function _authorizeUpgrade(address newImplementation) internal override onlyOwner {}

    // 创建拍卖
    function createAuction(address _nftContract, uint256 _tokenId, uint256 _duration) external {
        IERC721(_nftContract).transferFrom(msg.sender, address(this), _tokenId);
        
        auctionCounter++;
        auctions[auctionCounter] = Auction({
            seller: msg.sender,
            nftContract: _nftContract,
            tokenId: _tokenId,
            highestBid: 0,
            highestBidder: address(0),
            endTime: block.timestamp + _duration,
            active: true
        });
        emit AuctionCreated(auctionCounter, msg.sender, block.timestamp + _duration);
    }

    // 使用 ETH 出价
    function bid(uint256 _auctionId) external payable {
        Auction storage auction = auctions[_auctionId];
        require(auction.active && block.timestamp < auction.endTime, "Auction ended or inactive");
        require(msg.value > auction.highestBid, "Bid too low");

        // 记录上一位最高出价者信息（用于后续退款）
        address previousBidder = auction.highestBidder;
        uint256 previousBid = auction.highestBid;

        // 先更新状态（CEI 模式）
        auction.highestBid = msg.value;
        auction.highestBidder = msg.sender;
        emit BidPlaced(_auctionId, msg.sender, msg.value);

        // 退还上一位最高出价者的资金
        if (previousBidder != address(0)) {
            (bool success, ) = payable(previousBidder).call{value: previousBid}("");
            require(success, "Refund failed");
        }
    }

    // 结束拍卖并结算
    function endAuction(uint256 _auctionId) external {
        Auction storage auction = auctions[_auctionId];
        require(block.timestamp >= auction.endTime, "Auction not ended");
        require(auction.active, "Already settled");

        auction.active = false;
        if (auction.highestBidder != address(0)) {
            IERC721(auction.nftContract).transferFrom(address(this), auction.highestBidder, auction.tokenId);
            (bool success, ) = payable(auction.seller).call{value: auction.highestBid}("");
            require(success, "Payment to seller failed");
            emit AuctionEnded(_auctionId, auction.highestBidder, auction.highestBid);
        } else {
            // 无人出价，退还 NFT
            IERC721(auction.nftContract).transferFrom(address(this), auction.seller, auction.tokenId);
        }
    }

    // 获取当前 ETH 对应的 USD 价值（用于前端展示或业务逻辑校验）
    function getEthToUsdValue(uint256 ethAmount) public view returns (uint256) {
        (, int256 price,,,) = ethUsdPriceFeed.latestRoundData();
        require(price > 0, "Invalid price");
        // Chainlink 价格通常为 8 位小数
        return (ethAmount * uint256(price)) / 1e8;
    }

    // UUPS 升级预留存储空间，防止未来版本存储碰撞
    uint256[50] private __gap;
}