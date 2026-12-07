// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {LossMining} from "../src/LossMining.sol";
import {Jackpot} from "../src/Jackpot.sol";
import {Coin} from "../src/Coin.sol";
import {Test, console2} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import {IMontraFactory} from "../script/LaunchMontra.s.sol";

/// @notice The coin's launch on Montra, against the real factory on Elysium: what the first buy of
///         the loss-mining reserve costs and returns, and that the coin is the plain ERC-20 the
///         exchange's reward contracts need.
///         Runs only with ELYSIUM_RPC_URL set.
contract LaunchMontraForkTest is Test {
    IMontraFactory constant FACTORY = IMontraFactory(0x38D3ef3A06D18fA3286Fb5dEAfe611be725fcD15);
    /// @dev HYPE pair, 3% fee, 60 second anti-snipe window.
    uint256 constant CONFIG = 22;
    uint256 constant SUPPLY = 1_000_000_000e18;

    address creator = makeAddr("creator");

    function setUp() public {
        string memory rpc = vm.envOr("ELYSIUM_RPC_URL", string(""));
        if (bytes(rpc).length == 0) {
            vm.skip(true);
            return;
        }
        vm.createSelectFork(rpc);
        vm.deal(creator, 1_000 ether);
    }

    function _launch(uint256 firstBuy, uint256 minOut) internal returns (address coin) {
        IMontraFactory.LaunchParams memory p;
        p.name = "Styx";
        p.symbol = "STYX";
        p.profile.logo = "https://example.invalid/logo.png";
        p.configId = CONFIG;
        p.supply = SUPPLY;
        p.feeRecipients = new address[](1);
        p.feeRecipients[0] = creator;
        p.feeShares = new uint16[](1);
        p.feeShares[0] = 10_000;
        p.firstBuyAmount = firstBuy;
        p.firstBuyMinOut = minOut;
        uint256 fee = FACTORY.launchFee();
        vm.prank(creator, creator);
        (coin,) = FACTORY.launch{value: fee + firstBuy}(p);
    }

    function test_the_tier_is_what_the_launch_expects() public view {
        IMontraFactory.LaunchConfig memory c = FACTORY.getConfig(CONFIG);
        assertTrue(c.exists && c.enabled && FACTORY.launchEnabled());
        assertEq(c.quote, address(0), "paired with HYPE");
        assertEq(c.totalFeePips, 30_000, "3% fee");
        assertEq(c.totalFeeMinPips, 13_000, "can be lowered to 1.3%");
        assertEq(c.protocolFeePips, 4_000, "0.4% to Montra");
        assertEq(c.earlyBuyFeeWindow, 60);
        assertEq(c.baseSupply, SUPPLY);
    }

    function test_the_whole_supply_goes_to_the_pool_and_the_first_buy_to_the_creator() public {
        address coin = _launch(12 ether, 1);
        // Montra burns the few wei of coin that rounding leaves out of the pool.
        assertApproxEqAbs(IERC20(coin).totalSupply(), SUPPLY, 1e9);
        uint256 bought = IERC20(coin).balanceOf(creator);
        console2.log("12 HYPE buys, whole coins", bought / 1e18);
        assertGt(bought, SUPPLY / 10);
        assertEq(creator.balance, 1_000 ether - 12 ether - FACTORY.launchFee());
    }

    /// @dev The number tools/launch-montra.sh needs: the HYPE that buys a fifth of the supply.
    function test_what_a_fifth_of_the_supply_costs() public {
        uint256 lo = 1 ether;
        uint256 hi = 40 ether;
        for (uint256 i; i < 24; ++i) {
            uint256 mid = (lo + hi) / 2;
            uint256 snap = vm.snapshotState();
            address coin = _launch(mid, 1);
            uint256 bought = IERC20(coin).balanceOf(creator);
            vm.revertToState(snap);
            if (bought >= SUPPLY / 5) hi = mid;
            else lo = mid;
        }
        console2.log("HYPE wei for 20% of the supply", hi);
        assertGt(hi, 5 ether);
        assertLt(hi, 20 ether);
    }

    function test_the_coin_is_a_plain_erc20_cheap_enough_for_loss_mining() public {
        address coin = _launch(12 ether, 1);
        address loser = makeAddr("loser");
        vm.prank(creator);
        uint256 gas = gasleft();
        IERC20(coin).transfer(loser, 1_000e18);
        gas -= gasleft();
        console2.log("transfer gas", gas);
        assertEq(IERC20(coin).balanceOf(loser), 1_000e18, "no tax on transfer");
        // Only the transfer: the whole payout, jackpot ticket included, is test_what_paying_a_loser_costs.
        assertLt(gas, 80_000);
    }

    /// @dev What loss mining spends paying one loser, jackpot ticket included, with this coin and
    ///      with a plain ERC-20 for comparison. The Exchange gives the hook MINING_GAS for all of it.
    function _payoutGas(address coin, uint256 reserve) internal returns (uint256 used) {
        Jackpot jackpot = new Jackpot(IERC20(0xb47c4C8F73F009CC0C0d3f92B388d13E293F0B65), uint64(block.timestamp), 3600, 10_000);
        LossMining mining = new LossMining(IERC20(coin), address(this), 5_000_000e6, address(jackpot));
        jackpot.bind(address(mining));
        IERC20(coin).transfer(address(mining), reserve);
        address loser = makeAddr("fresh loser");
        uint256 before = gasleft();
        mining.onLoss{gas: 1_000_000}(loser, 1_000e6);
        used = before - gasleft();
        assertGt(IERC20(coin).balanceOf(loser), 0, "paid");
    }

    function test_what_paying_a_loser_costs() public {
        address coin = _launch(12 ether, 1);
        uint256 reserve = IERC20(coin).balanceOf(creator);
        vm.startPrank(creator);
        IERC20(coin).transfer(address(this), reserve);
        vm.stopPrank();
        uint256 montra = _payoutGas(coin, reserve);
        Coin plain = new Coin("Plain", "PLN", 1_000_000_000e18, address(this));
        uint256 basic = _payoutGas(address(plain), 200_000_000e18);
        console2.log("payout gas, Montra coin", montra);
        console2.log("payout gas, plain coin ", basic);
        // The Exchange hands the hook 250,000 (Exchange.MINING_GAS): room to spare for either.
        assertLt(montra, 220_000, "a Montra coin payout fits the mining gas");
    }

    function test_too_little_coin_for_the_first_buy_reverts_the_launch() public {
        IMontraFactory.LaunchParams memory p;
        p.name = "Styx";
        p.symbol = "STYX";
        p.profile.logo = "https://example.invalid/logo.png";
        p.configId = CONFIG;
        p.supply = SUPPLY;
        p.feeRecipients = new address[](1);
        p.feeRecipients[0] = creator;
        p.feeShares = new uint16[](1);
        p.feeShares[0] = 10_000;
        p.firstBuyAmount = 1 ether;
        p.firstBuyMinOut = SUPPLY;
        vm.prank(creator, creator);
        vm.expectRevert();
        FACTORY.launch{value: 1 ether}(p);
    }
}
