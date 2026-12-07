// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Script, console2} from "forge-std/Script.sol";
import {VmSafe} from "forge-std/Vm.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import {HypeDeposit, IPoolManagerSwap, IExchangeDepositFrom} from "../src/periphery/HypeDeposit.sol";

interface IExchangeUsdc {
    function usdc() external view returns (address);
}

/// @notice Deploys HypeDeposit for an Exchange that is already live. Anyone may deploy it: it has no
///         owner and can only ever credit its caller's own balance.
///
///        EXCHANGE        the deployed Exchange                      required
///        POOL_MANAGER    Uniswap v4's PoolManager                   Elysium's
///
///      forge script script/DeployHypeDeposit.s.sol --rpc-url $ELYSIUM_RPC_URL --broadcast --account <keystore>
contract DeployHypeDeposit is Script {
    /// @dev Uniswap v4's PoolManager on Elysium, from Uniswap's own deployment list.
    address internal constant ELYSIUM_POOL_MANAGER = 0xE2e105d3F7209A9DA11f83cCf3E7398a753823F1;

    function run() external returns (HypeDeposit zap) {
        address exchange = vm.envAddress("EXCHANGE");
        address poolManager = vm.envOr("POOL_MANAGER", ELYSIUM_POOL_MANAGER);
        require(exchange.code.length != 0, "EXCHANGE is not a contract");
        require(poolManager.code.length != 0, "POOL_MANAGER is not a contract on this chain");
        address usdc = IExchangeUsdc(exchange).usdc();

        vm.startBroadcast();
        zap = new HypeDeposit(IPoolManagerSwap(poolManager), IERC20(usdc), IExchangeDepositFrom(exchange));
        vm.stopBroadcast();
        require(address(zap.usdc()) == usdc && address(zap.exchange()) == exchange, "not built with the arguments given");
        console2.log("HypeDeposit", address(zap));

        if (!vm.isContext(VmSafe.ForgeContext.ScriptBroadcast)) return zap;
        string memory json = "hype";
        vm.serializeAddress(json, "poolManager", poolManager);
        string memory out = vm.serializeAddress(json, "hypeDeposit", address(zap));
        vm.writeJson(out, string.concat("./deployments/", vm.toString(block.chainid), "-hype.json"));
    }
}
