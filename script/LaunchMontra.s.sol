// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Script, console2} from "forge-std/Script.sol";
import {VmSafe} from "forge-std/Vm.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

/// @dev Montra's launch factory on Elysium, as much of it as a launch uses. From Montra's published
///      ABI (montramarkets.xyz/docs/abis.json) and checked against launches on the chain.
interface IMontraFactory {
    struct Socials {
        string telegram;
        string twitter;
        string discord;
        string website;
        string extra;
    }

    struct Profile {
        string logo;
        string description;
        Socials socials;
    }

    struct Permit {
        uint256 deadline;
        uint8 v;
        bytes32 r;
        bytes32 s;
    }

    struct LaunchParams {
        string name;
        string symbol;
        string metadataURI;
        Profile profile;
        uint256 configId;
        uint256 supply;
        bytes32 salt;
        address[] feeRecipients;
        uint16[] feeShares;
        uint256 firstBuyAmount;
        uint256 firstBuyMinOut;
        Permit permit;
    }

    struct LaunchConfig {
        uint256 moduleSetId;
        address quote;
        uint256 baseSupply;
        int24 tickSpacing;
        int24 startTick;
        uint24 graduationTicks;
        uint24 lpLineTicks;
        uint24 totalFeePips;
        uint24 totalFeeMinPips;
        uint24 protocolFeePips;
        uint24 lpFeePips;
        uint24 earlyBuyFeeStartPips;
        uint32 earlyBuyFeeWindow;
        address liquidityPolicy;
        bool liquiditySealed;
        uint32 streamDuration;
        uint16 pushBountyBps;
        uint128 pushFloor;
        bool enabled;
        bool exists;
    }

    function launch(LaunchParams calldata p) external payable returns (address token, bytes32 poolId);
    function getConfig(uint256 id) external view returns (LaunchConfig memory);
    function launchFee() external view returns (uint256);
    function launchEnabled() external view returns (bool);
    function predictTokenAddress(address sender, bytes32 salt, uint256 configId) external view returns (address);
}

/// @notice Launches the coin on Montra, Elysium's launchpad, and buys the loss-mining reserve in the
///         same transaction. It is the first half of giving the exchange its coin; the second is
///         script/AttachCoin.s.sol with COIN set to the coin this launches (tools/launch-montra.sh
///         runs both).
/// @dev Montra puts the whole supply in a Uniswap v4 pool against HYPE and locks it there for good.
///      Nothing is minted to anyone, so the coin that loss mining pays out has to be bought: the
///      first buy here, inside the launch transaction, before anyone else can trade and exempt from
///      the anti-snipe surcharge. It lands in the wallet that launches, which then hands it to loss
///      mining when the coin is attached.
///
///      What is fixed for good by this transaction: the name, the ticker, the picture, the
///      description, the links, the fee tier and who the creator's share of the fee goes to (that
///      address can later hand it on, or lower the fee, never raise it).
///
///        COIN_NAME        token name                                   "Styx"
///        COIN_SYMBOL      ticker                                       "STYX"
///        COIN_LOGO        https or ipfs link to the picture            required
///        COIN_DESCRIPTION shown on Montra                              ""
///        COIN_WEBSITE, COIN_TWITTER, COIN_TELEGRAM, COIN_DISCORD       links shown on Montra, "" for none
///        CONFIG_ID        Montra's launch tier                         22: HYPE pair, 3% fee, 60 s anti-snipe
///        FIRST_BUY        HYPE (in wei) spent on the first buy         required; 0 launches with no reserve
///        MIN_OUT          least coin the first buy may return          required when FIRST_BUY is not 0
///        FEE_RECIPIENT    who the creator's share of the fee is for    the wallet that launches
///        SALT             makes the coin's address                     0
///        FACTORY          Montra's factory                             Elysium's
contract LaunchMontra is Script {
    address internal constant ELYSIUM_FACTORY = 0x38D3ef3A06D18fA3286Fb5dEAfe611be725fcD15;

    function run() external returns (address coin, bytes32 poolId, uint256 bought) {
        IMontraFactory factory = IMontraFactory(vm.envOr("FACTORY", ELYSIUM_FACTORY));
        require(address(factory).code.length != 0, "FACTORY is not a contract on this chain");
        uint256 configId = vm.envOr("CONFIG_ID", uint256(22));
        uint256 firstBuy = vm.envUint("FIRST_BUY");
        uint256 minOut = firstBuy == 0 ? 0 : vm.envUint("MIN_OUT");

        IMontraFactory.LaunchConfig memory config = factory.getConfig(configId);
        require(factory.launchEnabled(), "Montra has launches paused");
        require(config.exists && config.enabled, "this CONFIG_ID is not open for launches");
        require(config.quote == address(0), "this CONFIG_ID does not pair with HYPE");
        require(config.liquidityPolicy == address(0) && !config.liquiditySealed, "this CONFIG_ID is not a plain launch tier");
        console2.log("fee, pips of 1,000,000 ", config.totalFeePips);
        console2.log("Montra's part, pips    ", config.protocolFeePips);
        console2.log("pool's part, pips      ", config.lpFeePips);
        console2.log("anti-snipe window, s   ", config.earlyBuyFeeWindow);

        IMontraFactory.LaunchParams memory p;
        p.name = vm.envOr("COIN_NAME", string("Styx"));
        p.symbol = vm.envOr("COIN_SYMBOL", string("STYX"));
        p.profile.logo = vm.envString("COIN_LOGO");
        p.profile.description = vm.envOr("COIN_DESCRIPTION", string(""));
        p.profile.socials.website = vm.envOr("COIN_WEBSITE", string(""));
        p.profile.socials.twitter = vm.envOr("COIN_TWITTER", string(""));
        p.profile.socials.telegram = vm.envOr("COIN_TELEGRAM", string(""));
        p.profile.socials.discord = vm.envOr("COIN_DISCORD", string(""));
        p.configId = configId;
        p.supply = config.baseSupply;
        p.salt = vm.envOr("SALT", bytes32(0));
        p.firstBuyAmount = firstBuy;
        p.firstBuyMinOut = minOut;
        require(bytes(p.profile.logo).length != 0, "COIN_LOGO is empty: the picture cannot be added later");

        uint256 fee = factory.launchFee();
        vm.startBroadcast();
        (, address deployer,) = vm.readCallers();
        p.feeRecipients = new address[](1);
        p.feeRecipients[0] = vm.envOr("FEE_RECIPIENT", deployer);
        p.feeShares = new uint16[](1);
        p.feeShares[0] = 10_000;
        require(p.feeRecipients[0] != address(0) && p.feeRecipients[0] != address(1), "FEE_RECIPIENT must be a wallet");
        require(deployer.balance >= fee + firstBuy, "the launching wallet does not hold the launch fee and the first buy");
        (coin, poolId) = factory.launch{value: fee + firstBuy}(p);
        vm.stopBroadcast();

        bought = IERC20(coin).balanceOf(deployer);
        // Montra burns the few wei of coin that rounding leaves out of the pool.
        require(
            coin.code.length != 0 && IERC20(coin).totalSupply() <= p.supply && IERC20(coin).totalSupply() > p.supply - 1e12,
            "the coin was not launched as asked"
        );
        require(bought >= minOut, "the first buy returned less than MIN_OUT");
        console2.log("Coin        ", coin);
        console2.log("First buy, HYPE wei", firstBuy);
        console2.log("Bought, coin wei   ", bought);

        if (!vm.isContext(VmSafe.ForgeContext.ScriptBroadcast)) return (coin, poolId, bought);
        string memory json = "launch";
        vm.serializeAddress(json, "coin", coin);
        vm.serializeBytes32(json, "poolId", poolId);
        vm.serializeUint(json, "configId", configId);
        vm.serializeAddress(json, "feeRecipient", p.feeRecipients[0]);
        vm.serializeUint(json, "firstBuy", firstBuy);
        string memory out = vm.serializeUint(json, "bought", bought);
        vm.writeJson(out, string.concat("./deployments/", vm.toString(block.chainid), "-launch.json"));
    }
}
