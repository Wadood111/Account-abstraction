//SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {IAccount} from "lib/account-abstraction/contracts/interfaces/IAccount.sol";
import {PackedUserOperation} from "lib/account-abstraction/contracts/interfaces/PackedUserOperation.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {MessageHashUtils} from "@openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol"; //Helper to convert a hash into eth_sign format (toEthSignedMessageHash).
import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol"; //for signature verification(taught by cara)
import {SIG_VALIDATION_FAILED, SIG_VALIDATION_SUCCESS} from "lib/account-abstraction/contracts/core/Helpers.sol";
import {IEntryPoint} from "lib/account-abstraction/contracts/interfaces/IEntryPoint.sol"; //Interface of the ERC-4337 EntryPoint contract (the “router” of all UserOps).

//this is a Minimal Account Abstraction (ERC-4337) smart wallet.
contract MinimalAccount is IAccount, Ownable {
    /*//////////////////////////////////////////////////////////////
                                 ERRORS
    //////////////////////////////////////////////////////////////*/
    error MinimalAccount__NotFromEntryPoint();
    error MinimalAccount__NotFromEntryPointOrOwner();
    error MinimalAccount__CallFailed(bytes);

    /*//////////////////////////////////////////////////////////////
                            STATE VARIABLES
    //////////////////////////////////////////////////////////////*/
    IEntryPoint private immutable i_entryPoint; //Stores the EntryPoint address.[a type storing contract]

    //we can create our nonce(telling how it should be)
    // anything like the hash should be in order
    //its gonna be a mapping and all
    // but we will use in built nonce from entrypoint

    /*//////////////////////////////////////////////////////////////
                               MODIFIERS
    //////////////////////////////////////////////////////////////*/
    modifier requireFromEntryPoint() {
        if (msg.sender != address(i_entryPoint)) {
            revert MinimalAccount__NotFromEntryPoint();
        }
        _;
    } //making sure this function can only be called by entrypoint.sol

    modifier requireFromEntryPointOrOwner() {
        if (msg.sender != address(i_entryPoint) && msg.sender != owner()) {
            revert MinimalAccount__NotFromEntryPointOrOwner();
        }
        _;
    }

    /*//////////////////////////////////////////////////////////////
                               FUNCTIONS
    //////////////////////////////////////////////////////////////*/
    constructor(address entryPoint) Ownable(msg.sender) {
        //Uses OpenZeppelin’s Ownable → makes msg.sender (the deployer) the initial wallet owner.
        i_entryPoint = IEntryPoint(entryPoint); //non changable
    }

    receive() external payable {} //Allows the account to hold funds.

    /*//////////////////////////////////////////////////////////////
                           EXTERNAL FUNCTIONS
    //////////////////////////////////////////////////////////////*/
    function execute(
        //execute lets the account perform any transaction (call another contract).
        address dest,
        uint256 value,
        bytes calldata functionData
    ) external requireFromEntryPointOrOwner {
        (bool success, bytes memory result) = dest.call{value: value}(
            functionData //Uses low-level call to forward functionData.
        );
        if (!success) {
            revert MinimalAccount__CallFailed(result);
        }
    }

    function validateUserOp(
        //simple one(only this contract owner(minimalAccount) can send transactions)
        PackedUserOperation calldata userOp,
        bytes32 userOpHash,
        uint256 missingAccountFunds
    ) external requireFromEntryPoint returns (uint256 validationData) {
        validationData = _validateSignature(userOp, userOpHash); //checks if owner signed the userOp
        _payPreFund(missingAccountFunds); //sends ETH to EntryPoint for gas
    }

    ///userOpHash is a type EIP191 Hash(that we need to convert) using messagehashutils
    function _validateSignature(
        PackedUserOperation calldata userOp,
        bytes32 userOpHash
    ) internal view returns (uint256 validationData) {
        //this is where we put our core code logic for any different way of approving transaction
        //example(google session , 3-4 freind approval)
        bytes32 ethSignedMessageHashed = MessageHashUtils
            .toEthSignedMessageHash(userOpHash); //Converts userOpHash into an Ethereum signed message (eth_sign format).
        address signer = ECDSA.recover(
            ethSignedMessageHashed,
            userOp.signature //Recovers the signer from userOp.signature.
        );

        if (signer != owner()) {
            return SIG_VALIDATION_FAILED;
        }
        return SIG_VALIDATION_SUCCESS;
    }

    function _payPreFund(uint256 missingAccountFunds) internal {
        (bool success, ) = payable(msg.sender).call{
            value: missingAccountFunds,
            gas: type(uint256).max
        }("");
        success;
    }

    /*//////////////////////////////////////////////////////////////
                                GETTERS
    //////////////////////////////////////////////////////////////*/
    function getEntryPoint() external view returns (address) {
        return address(i_entryPoint);
    }
}
//. Within the ERC-4337 standard, what is the role of 'Bundlers'?

//To select UserOperations from an alternative mempool and package them into a single transaction bundle for the EntryPoint contract.
