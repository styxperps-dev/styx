import { getAddress, getContractAddress, zeroAddress } from "viem";

// This is a local deployment record, never a value supplied by the public API.
export function depositPinFrom(deployment) {
  if (!deployment) return null;
  if (deployment.chainId !== 99901 || deployment.name !== "Styx") throw Error("The live deployment record must name Styx on Elysium, chain 99901.");
  if (!deployment.deposits) return null;
  const deposits = getAddress(deployment.deposits);
  if (deposits === zeroAddress) throw Error("The Deposits address is zero.");
  // Deposits creates its immutable DepositBox as its first CREATE, in its constructor.
  return { deposits, box: getContractAddress({ from: deposits, nonce: 1n }) };
}
