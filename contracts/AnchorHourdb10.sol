// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;
import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {Context} from "@openzeppelin/contracts/utils/Context.sol";
import {Strings} from "@openzeppelin/contracts/utils/Strings.sol";
import {Base64} from "@openzeppelin/contracts/utils/Base64.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

import {GoodBuildContext} from "./goodbuild/GoodBuildContext.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

error AlreadySetUp();
error NotForThisWallet();
error CheckTheDetails();
error NotOpenRightNow();
error AlreadyDone();
error NothingToCollect();

abstract contract StudioApp is ReentrancyGuard, GoodBuildContext {
    using SafeERC20 for IERC20;

    IERC20 public immutable gd;
    /// The person this app belongs to: their own wallet, passed in, because GoodBuild's daily contract deploys it.
    address public publisher;
    /// G$ this app holds for people. Never more than its balance.
    uint256 public held;

    event MoneyIn(address indexed from, uint256 amount);
    event MoneyOut(address indexed to, uint256 amount);

    constructor(IERC20 gd_, address publisher_) {
        gd = gd_;
        if (publisher_ != address(0)) _start(publisher_);
    }

    /// Runs only while a pointer to the master is being created: a contract has no code until its creation ends.
    function setUp(address publisher_) external {
        if (address(this).code.length != 0 || publisher_ == address(0)) revert AlreadySetUp();
        _start(publisher_);
    }

    function _start(address publisher_) private {
        publisher = publisher_;
        _begin();
    }

    function _begin() internal virtual {}

    modifier onlyPublisher() {
        if (_msgSender() != publisher) revert NotForThisWallet();
        _;
    }

    function _take(uint256 amount) internal {
        if (amount == 0) revert CheckTheDetails();
        held += amount;
        emit MoneyIn(_msgSender(), amount);
        gd.safeTransferFrom(_msgSender(), address(this), amount);
    }

    function _give(address to, uint256 amount) internal {
        if (amount == 0) return;
        held -= amount;
        emit MoneyOut(to, amount);
        gd.safeTransfer(to, amount);
    }

    function _words(string calldata text) internal pure {
        if (bytes(text).length == 0 || bytes(text).length > 96) revert CheckTheDetails();
    }

    /// Longer writing: a page, a pitch, a message.
    function _long(string calldata text) internal pure {
        if (bytes(text).length == 0 || bytes(text).length > 280) revert CheckTheDetails();
    }

    /// Which records a page holds, newest first: the place after its newest one, and how many it has.
    function _page(uint256 count, uint256 back, uint256 size) internal pure returns (uint256 top, uint256 shown) {
        top = back > count / size ? 0 : count - back * size;
        shown = _min(top, size);
    }

    function _pages(uint256 count, uint256 size) internal pure returns (uint256) { return count == 0 ? 1 : (count + size - 1) / size; }

    function _min(uint256 a, uint256 b) internal pure returns (uint256) {
        return a < b ? a : b;
    }
}

contract AnchorHourdb10 is ERC721, StudioApp {
    using Strings for uint256;

    uint256 public minted;

    constructor(IERC20 gd_, address publisher_) ERC721("", "") StudioApp(gd_, publisher_) {}

    function name() public pure override returns (string memory) { return "Golden Hour"; }
    function symbol() public pure override returns (string memory) { return "HOUR"; }

    function _msgSender() internal view override(Context, GoodBuildContext) returns (address) { return GoodBuildContext._msgSender(); }
    function _msgData() internal view override(Context, GoodBuildContext) returns (bytes calldata) { return GoodBuildContext._msgData(); }
    function _contextSuffixLength() internal view override(Context, GoodBuildContext) returns (uint256) { return GoodBuildContext._contextSuffixLength(); }

    /// The whole NFT is on Celo: its picture and details come from this contract, not from a website.
    function _art(string memory title, string memory line, string memory colour, uint256 id) private pure returns (string memory) {
        string memory image = Base64.encode(abi.encodePacked(
            '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 320 420"><rect width="320" height="420" rx="24" fill="', colour,
            '"/><circle cx="160" cy="165" r="', (50 + id * 17 % 45).toString(), '" fill="#fff" opacity=".22"/><circle cx="', (90 + id * 53 % 140).toString(),
            '" cy="150" r="34" fill="#fff" opacity=".5"/><g fill="#fff" font-family="sans-serif" text-anchor="middle"><text x="160" y="318" font-size="26" font-weight="700">', title,
            '</text><text x="160" y="350" font-size="17">', line, "</text></g></svg>"));
        return string.concat("data:application/json;base64,", Base64.encode(abi.encodePacked(
            '{"name":"', title, " #", id.toString(), '","description":"', line, '","image":"data:image/svg+xml;base64,', image, '"}')));
    }

    error SoldOut();
    error PriceWentUp();

    struct Look { uint256 time; string title; uint256 startPrice; uint256 endPrice; uint256 starts; uint256 ends; uint256 copies; uint256 sold; uint256 price; uint256 last; uint256 owed; uint256 mine; bool over; bool paidOut; address[] buyers; uint256[] paid; }

    string public title;
    uint256 public startPrice;
    uint256 public endPrice;
    uint256 public starts;
    uint256 public ends;
    uint256 public copies;
    uint256 public last;
    bool public paidOut;
    mapping(address => uint256) public spent;
    mapping(address => uint256) public bought;
    mapping(uint256 => address) private buyerOf;
    mapping(uint256 => uint256) private paidFor;

    function startDrop(string calldata title_, uint256 start_, uint256 end_, uint256 hours_, uint256 copies_) external onlyPublisher {
        if (starts != 0) revert AlreadyDone();
        _words(title_);
        if (end_ == 0 || start_ <= end_ || hours_ == 0 || hours_ > 168 || copies_ == 0 || copies_ > 200) revert CheckTheDetails();
        (title, startPrice, endPrice, starts, ends, copies) = (title_, start_, end_, block.timestamp, block.timestamp + hours_ * 1 hours, copies_);
    }

    function priceNow() public view returns (uint256) {
        if (starts == 0) return 0;
        if (block.timestamp >= ends) return endPrice;
        return startPrice - (startPrice - endPrice) * (block.timestamp - starts) / (ends - starts);
    }

    function isOver() public view returns (bool) { return starts != 0 && (block.timestamp >= ends || minted == copies); }

    function buy(uint256 most) external nonReentrant {
        if (starts == 0 || block.timestamp >= ends) revert NotOpenRightNow();
        if (minted == copies) revert SoldOut();
        uint256 price = priceNow();
        if (price > most) revert PriceWentUp();
        last = price;
        spent[_msgSender()] += price;
        ++bought[_msgSender()];
        _mint(_msgSender(), ++minted);
        (buyerOf[minted], paidFor[minted]) = (_msgSender(), price);
        _take(price);
    }

    function owedTo(address who) public view returns (uint256) { return isOver() ? spent[who] - bought[who] * last : 0; }

    function takeDifference() external nonReentrant {
        uint256 out = owedTo(_msgSender());
        if (out == 0) revert NothingToCollect();
        spent[_msgSender()] -= out;
        _give(_msgSender(), out);
    }

    function collect() external onlyPublisher nonReentrant {
        if (!isOver() || paidOut || minted == 0) revert NotOpenRightNow();
        paidOut = true;
        _give(publisher, minted * last);
    }

    function tokenURI(uint256 id) public view override returns (string memory) {
        _requireOwned(id);
        return _art("Golden Hour", string.concat("Copy ", id.toString(), " of ", copies.toString()), "#8c3b00", id);
    }

    function look(address user) external view returns (Look memory v) {
        uint256 size = _min(minted, 12);
        v.time = block.timestamp;
        v.title = title;
        v.startPrice = startPrice;
        v.endPrice = endPrice;
        v.starts = starts;
        v.ends = ends;
        v.copies = copies;
        v.sold = minted;
        v.price = priceNow();
        v.last = last;
        v.owed = owedTo(user);
        v.mine = bought[user];
        v.over = isOver();
        v.paidOut = paidOut;
        v.buyers = new address[](size);
        v.paid = new uint256[](size);
        for (uint256 i; i < size; ++i) (v.buyers[i], v.paid[i]) = (buyerOf[minted - i], paidFor[minted - i]);
    }
}
