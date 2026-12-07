// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

import {HypeDeposit, IPoolManagerSwap, IExchangeDepositFrom} from "../src/periphery/HypeDeposit.sol";

contract Dollar is ERC20("USD Coin", "USDC") {
    function decimals() public pure override returns (uint8) {
        return 6;
    }

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}

interface IUnlockCallback {
    function unlockCallback(bytes calldata data) external returns (bytes memory);
}

/// @dev A pool manager that sells USDC for HYPE at a fixed price and can be told to fill only part
///      of what it is offered. It keeps Uniswap's rule that what a swap moves must be settled before
///      the unlock ends.
contract PoolManagerStub {
    Dollar public immutable usdc;
    /// @notice USDC units paid per whole HYPE.
    uint256 public price = 60e6;
    /// @notice How much of the HYPE offered is taken, in basis points.
    uint256 public fillBps = 10_000;
    bytes32 public lastKey;
    int256 private owedHype;
    int256 private owedUsdc;

    constructor(Dollar usdc_) {
        usdc = usdc_;
    }

    function set(uint256 price_, uint256 fillBps_) external {
        price = price_;
        fillBps = fillBps_;
    }

    function unlock(bytes calldata data) external returns (bytes memory result) {
        result = IUnlockCallback(msg.sender).unlockCallback(data);
        require(owedHype == 0 && owedUsdc == 0, "CurrencyNotSettled");
    }

    function swap(IPoolManagerSwap.PoolKey memory key, IPoolManagerSwap.SwapParams memory params, bytes calldata)
        external
        returns (int256)
    {
        require(key.currency0 == address(0) && key.currency1 == address(usdc) && key.hooks == address(0), "key");
        require(params.zeroForOne && params.amountSpecified < 0, "params");
        lastKey = keccak256(abi.encode(key));
        uint256 taken = uint256(-params.amountSpecified) * fillBps / 10_000;
        uint256 out = taken * price / 1e18;
        owedHype += int256(taken);
        owedUsdc += int256(out);
        return (-int256(taken) << 128) | int256(uint256(uint128(out)));
    }

    function settle() external payable returns (uint256) {
        owedHype -= int256(msg.value);
        return msg.value;
    }

    function take(address currency, address to, uint256 amount) external {
        require(currency == address(usdc), "currency");
        owedUsdc -= int256(amount);
        usdc.mint(to, amount);
    }
}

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

contract RefusesHype {
    function go(HypeDeposit zap) external payable returns (uint256) {
        return zap.deposit{value: msg.value}(3000, 60, 1, block.timestamp);
    }
}

contract Reenters {
    HypeDeposit zap;
    uint256 public second;
    bool entered;

    function go(HypeDeposit zap_) external payable {
        zap = zap_;
        zap.deposit{value: msg.value}(3000, 60, 1, block.timestamp);
    }

    receive() external payable {
        // The refund arrives here: use it to deposit again. It is this contract's own money.
        if (entered) return;
        entered = true;
        second = zap.deposit{value: msg.value}(3000, 60, 1, block.timestamp);
    }
}

contract HypeDepositTest is Test {
    Dollar usdc;
    PoolManagerStub pool;
    ExchangeStub exchange;
    HypeDeposit zap;
    address trader = makeAddr("trader");

    function setUp() public {
        usdc = new Dollar();
        pool = new PoolManagerStub(usdc);
        exchange = new ExchangeStub(usdc);
        zap = new HypeDeposit(IPoolManagerSwap(address(pool)), usdc, exchange);
        vm.deal(trader, 100 ether);
    }

    function test_hype_becomes_the_senders_usdc_balance() public {
        vm.prank(trader);
        uint256 out = zap.deposit{value: 2 ether}(3000, 60, 119e6, block.timestamp);
        assertEq(out, 120e6);
        assertEq(exchange.balanceOf(trader), 120e6);
        assertEq(trader.balance, 98 ether);
        assertEq(address(zap).balance, 0);
        assertEq(usdc.balanceOf(address(zap)), 0);
        assertEq(address(pool).balance, 2 ether);
    }

    function test_the_pool_is_the_hookless_one_the_sender_named() public {
        vm.prank(trader);
        zap.deposit{value: 1 ether}(10000, 200, 1, block.timestamp);
        assertEq(
            pool.lastKey(), keccak256(abi.encode(IPoolManagerSwap.PoolKey(address(0), address(usdc), 10000, 200, address(0))))
        );
    }

    function test_what_the_pool_does_not_take_goes_back() public {
        pool.set(60e6, 2_500);
        vm.prank(trader);
        uint256 out = zap.deposit{value: 4 ether}(3000, 60, 1, block.timestamp);
        assertEq(out, 60e6, "a quarter of 4 HYPE at $60");
        assertEq(trader.balance, 99 ether, "three HYPE came back");
        assertEq(address(zap).balance, 0);
        assertEq(exchange.balanceOf(trader), 60e6);
    }

    function test_a_sender_that_cannot_take_the_refund_reverts_whole() public {
        pool.set(60e6, 2_500);
        RefusesHype stubborn = new RefusesHype();
        vm.deal(address(this), 4 ether);
        vm.expectRevert(HypeDeposit.RefundFailed.selector);
        stubborn.go{value: 4 ether}(zap);
        assertEq(exchange.balanceOf(address(stubborn)), 0);
    }

    function test_a_refund_used_to_deposit_again_only_ever_credits_its_sender() public {
        pool.set(60e6, 5_000);
        Reenters again = new Reenters();
        vm.deal(address(this), 4 ether);
        again.go{value: 4 ether}(zap);
        // 2 HYPE taken the first time, then 1 of the 2 refunded: $180 in all, all of it its own.
        assertEq(exchange.balanceOf(address(again)), 180e6);
        assertEq(address(zap).balance, 0);
        assertEq(usdc.balanceOf(address(zap)), 0);
    }

    function test_less_than_the_minimum_reverts() public {
        vm.prank(trader);
        vm.expectRevert(abi.encodeWithSelector(HypeDeposit.TooLittleReceived.selector, 60e6));
        zap.deposit{value: 1 ether}(3000, 60, 60e6 + 1, block.timestamp);
        assertEq(trader.balance, 100 ether);
    }

    function test_a_pool_that_pays_nothing_reverts_even_with_no_minimum() public {
        pool.set(0, 10_000);
        vm.prank(trader);
        vm.expectRevert(abi.encodeWithSelector(HypeDeposit.TooLittleReceived.selector, 0));
        zap.deposit{value: 1 ether}(3000, 60, 0, block.timestamp);
    }

    function test_deadline_zero_value_and_callback_guards() public {
        vm.startPrank(trader);
        vm.expectRevert(HypeDeposit.Expired.selector);
        zap.deposit{value: 1 ether}(3000, 60, 1, block.timestamp - 1);
        vm.expectRevert(HypeDeposit.ZeroAmount.selector);
        zap.deposit(3000, 60, 1, block.timestamp);
        vm.expectRevert(HypeDeposit.NotPoolManager.selector);
        zap.unlockCallback(abi.encode(uint256(1 ether), uint24(3000), int24(60)));
        vm.stopPrank();
    }

    function test_plain_hype_sent_to_it_is_refused() public {
        vm.prank(trader);
        (bool ok,) = address(zap).call{value: 1 ether}("");
        assertFalse(ok);
    }

    function test_zero_addresses_are_refused() public {
        vm.expectRevert(HypeDeposit.ZeroAddress.selector);
        new HypeDeposit(IPoolManagerSwap(address(0)), usdc, exchange);
        vm.expectRevert(HypeDeposit.ZeroAddress.selector);
        new HypeDeposit(IPoolManagerSwap(address(pool)), IERC20(address(0)), exchange);
        vm.expectRevert(HypeDeposit.ZeroAddress.selector);
        new HypeDeposit(IPoolManagerSwap(address(pool)), usdc, IExchangeDepositFrom(address(0)));
    }

    function testFuzz_every_wei_is_accounted_for(uint96 value, uint16 fill, uint64 price) public {
        value = uint96(bound(value, 1e12, 1_000_000 ether));
        fill = uint16(bound(fill, 1, 10_000));
        price = uint64(bound(price, 1e6, 1_000e6));
        pool.set(price, fill);
        vm.deal(trader, value);
        uint256 taken = uint256(value) * fill / 10_000;
        uint256 expected = taken * price / 1e18;
        vm.prank(trader);
        if (expected == 0) {
            vm.expectPartialRevert(HypeDeposit.TooLittleReceived.selector);
            zap.deposit{value: value}(3000, 60, 0, block.timestamp);
            return;
        }
        uint256 out = zap.deposit{value: value}(3000, 60, 0, block.timestamp);
        assertEq(out, expected);
        assertEq(exchange.balanceOf(trader), expected);
        assertEq(trader.balance, value - taken);
        assertEq(address(zap).balance, 0);
        assertEq(usdc.balanceOf(address(zap)), 0);
    }
}
