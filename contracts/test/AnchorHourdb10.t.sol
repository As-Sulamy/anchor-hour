// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test, Actor} from "@goodbuild/Test.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

interface PaymentObserver { function onFixturePayment() external; }

contract CallbackDollar is ERC20 {
    PaymentObserver private observer;
    uint256 public callbacks;

    constructor() ERC20("Test Dollar", "TEST") {}
    function mint(address to, uint256 amount) external { _mint(to, amount); }
    function observe(PaymentObserver next) external { observer = next; }

    function _update(address from, address to, uint256 amount) internal override {
        super._update(from, to, amount);
        PaymentObserver next = observer;
        if (address(next) != address(0)) {
            delete observer;
            ++callbacks;
            next.onFixturePayment();
        }
    }
}

import {AnchorHourdb10} from "../AnchorHourdb10.sol";

contract AnchorHourdb10Test is Test, PaymentObserver {
    CallbackDollar private gd;
    AnchorHourdb10 private app;
    Actor private guest;
    Actor private another;
    bool private nestedBlocked;

    function setUp() public {
        gd = new CallbackDollar();
        app = new AnchorHourdb10(gd, address(this));
        guest = newActor();
        another = newActor();
        gd.mint(address(this), 10000 ether);
        gd.mint(address(guest), 10000 ether);
        gd.approve(address(app), 10000 ether);
        app.startDrop("Bridge", 200 ether, 100 ether, 24, 5);
    }

    function testExploitUnauthorizedCall() public {
        app.buy(200 ether);
        expectRevert(guest, address(app), abi.encodeCall(app.collect, ()), "only the photographer collects");
        expectRevert(guest, address(app), abi.encodeCall(app.takeDifference, ()), "a stranger is owed nothing");
        assertEq(app.held(), 200 ether, "the payment is held until the drop ends");
    }

    function testExploitReentrancy() public {
        gd.observe(this);
        app.buy(200 ether);
        assertEq(gd.callbacks(), 1, "ERC20 observer ran during payment");
        assertTrue(nestedBlocked, "the nested operation was blocked");
        assertEq(app.minted(), 1, "one copy sold");
    }

    function onFixturePayment() external {
        require(msg.sender == address(gd));
        try app.buy(200 ether) {} catch { nestedBlocked = true; }
    }

    function testOwnerIsTheWalletPassedIn() public {
        assertEq(app.publisher(), address(this), "the wallet passed in is the publisher");
    }

    
}
