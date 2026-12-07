// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import {HypeDeposit, IPoolManagerSwap, IExchangeDepositFrom} from "../src/periphery/HypeDeposit.sol";

/// @dev Stands in for the Exchange: takes the caller's USDC and credits the user, as depositFor does.
contract ExchangeStub is IExchangeDepositFrom {
    IERC20 public immutable usdc;
    mapping(address => uint256) public balanceOf;

    constructor(IERC20 usdc_) {
        usdc = usdc_;
    }

    function depositFor(address user, uint256 amount) external {
        require(usdc.transferFrom(msg.sender, address(this), amount), "pull");
        balanceOf[user] += amount;
    }
}

/// @notice HypeDeposit against the real Uniswap v4 and the real USDC on Elysium.
///         Runs only with ELYSIUM_RPC_URL set:  ELYSIUM_RPC_URL=https://rpc.elysium.kinetiq.xyz forge test --match-contract HypeDepositFork
contract HypeDepositForkTest is Test {
    IPoolManagerSwap constant POOL_MANAGER = IPoolManagerSwap(0xE2e105d3F7209A9DA11f83cCf3E7398a753823F1);
    IERC20 constant USDC = IERC20(0xb47c4C8F73F009CC0C0d3f92B388d13E293F0B65);
    uint24 constant FEE = 3000;
    int24 constant SPACING = 60;

    HypeDeposit zap;
    ExchangeStub exchange;
    address trader = makeAddr("trader");

    function setUp() public {
        string memory rpc = vm.envOr("ELYSIUM_RPC_URL", string(""));
        if (bytes(rpc).length == 0) {
            vm.skip(true);
            return;
        }
        vm.createSelectFork(rpc);
        assertEq(block.chainid, 99901, "not Elysium");
        exchange = new ExchangeStub(USDC);
        zap = new HypeDeposit(POOL_MANAGER, USDC, exchange);
        vm.deal(trader, 100 ether);
    }

    function test_hype_becomes_the_senders_usdc_balance() public {
        vm.prank(trader);
        uint256 out = zap.deposit{value: 1 ether}(FEE, SPACING, 1e6, block.timestamp + 60);
        // One HYPE is worth tens of dollars: a result outside $5 to $500 means the wrong pool or units.
        assertGt(out, 5e6);
        assertLt(out, 500e6);
        assertEq(exchange.balanceOf(trader), out);
        assertEq(USDC.balanceOf(address(exchange)), out);
        assertEq(trader.balance, 99 ether);
        // Nothing stays behind.
        assertEq(address(zap).balance, 0);
        assertEq(USDC.balanceOf(address(zap)), 0);
    }

    function test_less_than_the_minimum_reverts_and_keeps_nothing() public {
        vm.prank(trader);
        vm.expectPartialRevert(HypeDeposit.TooLittleReceived.selector);
        zap.deposit{value: 1 ether}(FEE, SPACING, 1_000_000e6, block.timestamp + 60);
        assertEq(trader.balance, 100 ether);
    }

    function test_a_pool_that_does_not_exist_reverts() public {
        vm.prank(trader);
        vm.expectRevert();
        zap.deposit{value: 1 ether}(123, 7, 1, block.timestamp + 60);
        assertEq(trader.balance, 100 ether);
    }

    function test_past_the_deadline_reverts() public {
        vm.prank(trader);
        vm.expectRevert(HypeDeposit.Expired.selector);
        zap.deposit{value: 1 ether}(FEE, SPACING, 1, block.timestamp - 1);
    }

    function test_nothing_sent_reverts() public {
        vm.prank(trader);
        vm.expectRevert(HypeDeposit.ZeroAmount.selector);
        zap.deposit(FEE, SPACING, 1, block.timestamp + 60);
    }

    function test_only_uniswap_may_call_the_callback() public {
        vm.expectRevert(HypeDeposit.NotPoolManager.selector);
        zap.unlockCallback(abi.encode(uint256(1 ether), FEE, SPACING));
    }

    function test_a_large_deposit_gets_a_worse_price_and_the_minimum_guards_it() public {
        vm.deal(trader, 3_000 ether);
        vm.startPrank(trader);
        uint256 snap = vm.snapshotState();
        uint256 small = zap.deposit{value: 1 ether}(FEE, SPACING, 1, block.timestamp + 60);
        vm.revertToState(snap);
        // 2,000 HYPE moves this pool: each HYPE fetches less than the first one did.
        vm.expectPartialRevert(HypeDeposit.TooLittleReceived.selector);
        zap.deposit{value: 2_000 ether}(FEE, SPACING, small * 2_000, block.timestamp + 60);
        vm.stopPrank();
        assertEq(trader.balance, 3_000 ether);
    }

    function test_two_tiers_both_work() public {
        vm.startPrank(trader);
        uint256 a = zap.deposit{value: 0.1 ether}(3000, 60, 1, block.timestamp + 60);
        uint256 b = zap.deposit{value: 0.1 ether}(10000, 200, 1, block.timestamp + 60);
        vm.stopPrank();
        assertEq(exchange.balanceOf(trader), a + b);
    }
}
