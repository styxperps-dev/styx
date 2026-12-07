// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

interface IExchangeDepositFrom {
    function depositFor(address user, uint256 amount) external;
}

/// @dev As much of Uniswap v4's PoolManager as a single swap uses.
interface IPoolManagerSwap {
    struct PoolKey {
        address currency0;
        address currency1;
        uint24 fee;
        int24 tickSpacing;
        address hooks;
    }

    struct SwapParams {
        bool zeroForOne;
        int256 amountSpecified;
        uint160 sqrtPriceLimitX96;
    }

    function unlock(bytes calldata data) external returns (bytes memory);
    function swap(PoolKey memory key, SwapParams memory params, bytes calldata hookData) external returns (int256);
    function settle() external payable returns (uint256);
    function take(address currency, address to, uint256 amount) external;
}

/// @title HypeDeposit
/// @notice Deposits into the Exchange with the network's own coin: HYPE sent here is sold for USDC
///         in a Uniswap v4 pool and the USDC becomes the sender's balance on the Exchange, in one
///         transaction. The Exchange itself only ever sees USDC.
/// @dev What it cannot do matters as much:
///
///      - It holds nothing between calls. HYPE comes in with the call, USDC goes straight on to the
///        Exchange, and any HYPE the pool did not take goes back to the sender.
///      - The USDC can only become the sender's own Exchange balance. There is no recipient to name.
///      - It trades only in pools of HYPE against this USDC that have no hook: the sender picks the
///        pool's fee tier and tick spacing, and nothing else about it. No hook means no code but
///        Uniswap's runs inside the swap.
///      - The sender names the least USDC the deposit may come to (`minUsdc`) and a deadline. A pool
///        with a bad price, or none, makes the call revert; nothing is kept.
///      - No owner and no settings.
contract HypeDeposit {
    using SafeERC20 for IERC20;

    /// @dev One above Uniswap's lowest price: the swap runs as far as the pool's liquidity goes.
    uint160 private constant PRICE_LIMIT = 4295128739 + 1;

    IPoolManagerSwap public immutable poolManager;
    IERC20 public immutable usdc;
    IExchangeDepositFrom public immutable exchange;

    event Deposited(address indexed user, uint256 hypeIn, uint256 usdcOut);

    error ZeroAddress();
    error ZeroAmount();
    error Expired();
    error NotPoolManager();
    error TooLittleReceived(uint256 usdcOut);
    error BadSwap();
    error RefundFailed();

    constructor(IPoolManagerSwap poolManager_, IERC20 usdc_, IExchangeDepositFrom exchange_) {
        if (address(poolManager_) == address(0) || address(usdc_) == address(0) || address(exchange_) == address(0)) {
            revert ZeroAddress();
        }
        poolManager = poolManager_;
        usdc = usdc_;
        exchange = exchange_;
        usdc_.forceApprove(address(exchange_), type(uint256).max);
    }

    /// @notice Sells the HYPE sent with the call for USDC in the hookless HYPE/USDC pool with this
    ///         `fee` and `tickSpacing`, and deposits the USDC for the sender.
    /// @param minUsdc   the least USDC (6 decimals) the deposit may come to
    /// @param deadline  a Unix time after which the call reverts
    function deposit(uint24 fee, int24 tickSpacing, uint256 minUsdc, uint256 deadline)
        external
        payable
        returns (uint256 usdcOut)
    {
        if (block.timestamp > deadline) revert Expired();
        if (msg.value == 0) revert ZeroAmount();
        (uint256 paid, uint256 out) =
            abi.decode(poolManager.unlock(abi.encode(msg.value, fee, tickSpacing)), (uint256, uint256));
        if (out == 0 || out < minUsdc) revert TooLittleReceived(out);
        exchange.depositFor(msg.sender, out);
        emit Deposited(msg.sender, paid, out);
        // A pool that ran out of liquidity takes less than it was offered: the rest goes back.
        if (paid < msg.value) {
            (bool ok,) = msg.sender.call{value: msg.value - paid}("");
            if (!ok) revert RefundFailed();
        }
        return out;
    }

    /// @dev Uniswap calls this inside `unlock`: the swap, then paying the HYPE and taking the USDC.
    function unlockCallback(bytes calldata data) external returns (bytes memory) {
        if (msg.sender != address(poolManager)) revert NotPoolManager();
        (uint256 amountIn, uint24 fee, int24 tickSpacing) = abi.decode(data, (uint256, uint24, int24));
        // HYPE is the zero address, so it is always the pool's first currency.
        IPoolManagerSwap.PoolKey memory key =
            IPoolManagerSwap.PoolKey(address(0), address(usdc), fee, tickSpacing, address(0));
        if (amountIn > uint256(type(int256).max)) revert BadSwap();
        // forge-lint: disable-next-line(unsafe-typecast)
        int256 delta = poolManager.swap(key, IPoolManagerSwap.SwapParams(true, -int256(amountIn), PRICE_LIMIT), "");
        // The upper half is HYPE (owed by this contract, so not positive), the lower half USDC.
        // forge-lint: disable-next-line(unsafe-typecast)
        int128 hype = int128(delta >> 128);
        // forge-lint: disable-next-line(unsafe-typecast)
        int128 stable = int128(delta);
        if (hype > 0 || stable < 0) revert BadSwap();
        // forge-lint: disable-next-line(unsafe-typecast)
        uint256 paid = uint256(uint128(-hype));
        // forge-lint: disable-next-line(unsafe-typecast)
        uint256 out = uint256(uint128(stable));
        if (paid > amountIn) revert BadSwap();
        if (paid != 0) poolManager.settle{value: paid}();
        if (out != 0) poolManager.take(address(usdc), address(this), out);
        return abi.encode(paid, out);
    }
}
