// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Exchange} from "../src/Exchange.sol";
import {Deploy} from "./Deploy.s.sol";

/// @notice Lists the same markets on the fast exchange (DeployHybrid's paused proxy) as Deploy lists
///         on the original one, and admits the Batcher and both operators. Run by the proxy's owner,
///         right after DeployHybrid:
///
///             forge script script/ConfigureHybrid.s.sol --sig "configure()" --broadcast ...
///
/// @dev Reads deployments/<chain>-hybrid-candidate.json. Same environment as Deploy: CAP_BTC, CAP_ETH,
///      DEPTH_BTC, DEPTH_ETH, LISTINGS, OPERATOR, BACKUP_OPERATOR. Opens stay paused; the coin's
///      launch opens them.
contract ConfigureHybrid is Deploy {
    function configure() external {
        string memory record = vm.readFile(string.concat("deployments/", vm.toString(block.chainid), "-hybrid-candidate.json"));
        Exchange exchange = Exchange(vm.parseJsonAddress(record, ".exchange"));
        address batcher = vm.parseJsonAddress(record, ".batcher");
        uint256 capBtcInput = vm.envOr("CAP_BTC", DEFAULT_CAP_BTC);
        uint256 capEthInput = vm.envOr("CAP_ETH", DEFAULT_CAP_ETH);
        uint256 depthBtc = vm.envOr("DEPTH_BTC", DEFAULT_DEPTH);
        uint256 depthEth = vm.envOr("DEPTH_ETH", DEFAULT_DEPTH);
        require(capBtcInput <= type(uint96).max && capEthInput <= type(uint96).max, "market caps must fit uint96");
        require(depthBtc != 0 && depthBtc <= type(uint32).max && depthEth != 0 && depthEth <= type(uint32).max, "depths");
        // forge-lint: disable-start(unsafe-typecast)
        uint96 capBtc = uint96(capBtcInput);
        uint96 capEth = uint96(capEthInput);
        // forge-lint: disable-end(unsafe-typecast)
        address operator = vm.envOr("OPERATOR", address(0));
        address backupOperator = vm.envOr("BACKUP_OPERATOR", address(0));

        vm.startBroadcast();
        exchange.setOperator(batcher, true);
        exchange.listMarket(
            HL_BTC, "BTC", 1_000,
            // forge-lint: disable-next-line(unsafe-typecast)
            Exchange.Curve(RATE_MULTIPLIER, BTC_POSITION_MULTIPLIER, BTC_TICK, BTC_BUST_BUFFER, uint32(depthBtc)),
            MAX_KEEP_BPS, MAX_CONF_BPS, MAX_NOTIONAL, capBtc, capBtc
        );
        exchange.listMarket(
            HL_ETH, "ETH", 1_000,
            // forge-lint: disable-next-line(unsafe-typecast)
            Exchange.Curve(RATE_MULTIPLIER, ETH_POSITION_MULTIPLIER, ETH_TICK, ETH_BUST_BUFFER, uint32(depthEth)),
            MAX_KEEP_BPS, MAX_CONF_BPS, MAX_NOTIONAL, capEth, capEth
        );
        if (vm.envOr("LISTINGS", true)) {
            Listing[8] memory more = _listings();
            for (uint256 i; i < more.length; ++i) {
                Listing memory m = more[i];
                exchange.listMarket(
                    m.feed, m.symbol, m.maxLeverage,
                    Exchange.Curve(m.rateMultiplier, m.positionMultiplier, m.tick, LISTING_BUST_BUFFER, m.depth),
                    MAX_KEEP_BPS, MAX_CONF_BPS, m.maxNotional, m.cap, m.cap
                );
            }
        }
        if (operator != address(0)) exchange.setOperator(operator, true);
        if (backupOperator != address(0)) exchange.setOperator(backupOperator, true);
        vm.stopBroadcast();
        require(exchange.isOperator(batcher), "batcher not admitted");
    }
}
