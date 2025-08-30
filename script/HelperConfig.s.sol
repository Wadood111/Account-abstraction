//SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {EntryPoint} from "lib/account-abstraction/contracts/core/EntryPoint.sol";

//It’s designed to give you the right network parameters (like EntryPoint address, wallet account)
// depending on which chain you’re running on.
contract HelperConfig is Script {
    error HelperConfig__InvalidChainId();
    struct NetworkConfig {
        address entryPoint;
        address account;
    }

    uint256 constant ETH_SEPOLIA_CHAIN_ID = 11155111;
    uint256 constant ZKSYNC_CHAIN_ID = 300;
    uint256 constant LOCAL_CHAIN_ID = 31337;
    address constant BURNER_WALLET = 0x65f978405a5804B102a335347b4EF3f4ca7C75d4;
    // address constant FOUNDRY_DEFAULT_WALLET =
    //     0x1804c8AB1F12E6bbf3894d4083f33e07309d1f38;
    address constant ANVIL_DEFAULT_ACCOUNT =
        0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266;
    NetworkConfig public localNetworkConfig;

    mapping(uint256 => NetworkConfig) public networkConfigs;

    constructor() {
        networkConfigs[ETH_SEPOLIA_CHAIN_ID] = getEthSepoliaConfig();
        networkConfigs[ZKSYNC_CHAIN_ID] = getZksyncSepoliaConfig();
    }

    function getConfig() public returns (NetworkConfig memory) {
        return getConfigByChainId(block.chainid); //block.chainid gives the active chain ID (e.g., 11155111 for Sepolia).
    }

    function getConfigByChainId(
        uint256 chainId
    ) public returns (NetworkConfig memory) {
        if (chainId == LOCAL_CHAIN_ID) {
            return getOrCreateAnvilEthConfig();
        } else if (networkConfigs[chainId].account != address(0)) {
            //You could also check entryPoint != address(0) (but maybe for zkSync, entryPoint is deliberately 0, so that wouldn’t work).
            //meaning you already stored a config for this chain in your mapping. If so, return it.
            // explain?  (networkConfigs[chainId].account != address(0)) is simply checking “Do we have a valid config saved for this chain?”.
            return networkConfigs[chainId];
        } else {
            revert HelperConfig__InvalidChainId();
        }
    }

    function getEthSepoliaConfig() public pure returns (NetworkConfig memory) {
        return
            NetworkConfig({
                entryPoint: 0x5FF137D4b0FDCD49DcA30c7CF57E578a026d2789, //sepolia's entrypoint[that does all the works see notes or lect 1]
                // the ERC-4337 EntryPoint
                account: BURNER_WALLET
            });
    }

    function getZksyncSepoliaConfig()
        public
        pure
        returns (NetworkConfig memory)
    {
        return
            NetworkConfig({
                entryPoint: address(0), // There is no entrypoint in zkSync!
                //zkSync doesn’t use the ERC-4337 EntryPoint pattern (they have their own AA built into protocol).
                account: BURNER_WALLET
            });
    }

    function getOrCreateAnvilEthConfig() public returns (NetworkConfig memory) {
        if (localNetworkConfig.account != address(0)) {
            return localNetworkConfig;
        }

        //deploy mock
        console2.log("deploying mock....");
        vm.startBroadcast(ANVIL_DEFAULT_ACCOUNT);
        EntryPoint entryPoint = new EntryPoint(); //deployed mock entrypoint that will work fro local chain
        vm.stopBroadcast();

        localNetworkConfig = NetworkConfig({
            entryPoint: address(entryPoint), //deployed mock entrypoint that will work fro local chain
            account: ANVIL_DEFAULT_ACCOUNT
        });
        return localNetworkConfig;
    }
}

/*2. Default behavior of mappings

In Solidity, if you read a mapping at a key that hasn’t been set yet, it returns a default empty struct.

Example:

struct NetworkConfig {
    address entryPoint;
    address account;
}

mapping(uint256 => NetworkConfig) networkConfigs;


Now if you do:

networkConfigs[42]


(but you never set anything at key 42) → it gives:

{
  entryPoint: 0x0000000000000000000000000000000000000000,
  account:    0x0000000000000000000000000000000000000000
}


Both addresses default to zero.*/
