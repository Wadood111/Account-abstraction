// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {MinimalAccount} from "src/Ethereum/MinimalAccount.sol";
import {DeployMinimal} from "script/DeployMinimal.s.sol";
import {HelperConfig} from "script/HelperConfig.s.sol";
import {ERC20Mock} from "@openzeppelin/contracts/mocks/token/ERC20Mock.sol";
import {SendPackedUserOp, PackedUserOperation, IEntryPoint} from "script/SendPackedUserOp.s.sol";
import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import {MessageHashUtils} from "@openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol";

//import {ZkSyncChainChecker} from "lib/foundry-devops/src/ZkSyncChainChecker.sol";

contract MinimalAccountTest is Test {
    using MessageHashUtils for bytes32;

    HelperConfig helperConfig;
    MinimalAccount minimalAccount;
    ERC20Mock usdc;
    SendPackedUserOp sendPackedUserOp;

    address randomuser = makeAddr("randomUser");

    uint256 constant AMOUNT = 1e18;

    function setUp() public {
        DeployMinimal deploy = new DeployMinimal();
        (helperConfig, minimalAccount) = deploy.deployMinimalAccount();
        usdc = new ERC20Mock();
        sendPackedUserOp = new SendPackedUserOp(); //earlier not initialised (so it was showing zero account and failure of non contract address)
    }

    function testOwnerCanExecute() public {
        //arrange
        assertEq(usdc.balanceOf(address(minimalAccount)), 0);
        address dest = address(usdc);
        uint256 value = 0;
        bytes memory functionData = abi.encodeWithSelector(
            ERC20Mock.mint.selector,
            address(minimalAccount),
            AMOUNT
        );
        //act
        vm.prank(minimalAccount.owner());
        minimalAccount.execute(dest, value, functionData);
        //assert
        assertEq(usdc.balanceOf(address(minimalAccount)), AMOUNT);
    }

    function testNonOwnerCannotExecuteCommands() public {
        // Arrange
        assertEq(usdc.balanceOf(address(minimalAccount)), 0);
        address dest = address(usdc);
        uint256 value = 0;
        bytes memory functionData = abi.encodeWithSelector(
            ERC20Mock.mint.selector,
            address(minimalAccount),
            AMOUNT
        );
        // Act
        vm.prank(randomuser);
        vm.expectRevert(
            MinimalAccount.MinimalAccount__NotFromEntryPointOrOwner.selector
        );
        minimalAccount.execute(dest, value, functionData);
    }

    function testRecoverSignedOp() public {
        //arrange

        address dest = address(usdc);
        uint256 value = 0;
        bytes memory functionData = abi.encodeWithSelector( //functionData = what function we want to run on dest.
            ERC20Mock.mint.selector,
            address(minimalAccount),
            AMOUNT
        );
        bytes memory executeCallData = abi.encodeWithSelector( //“Hey MinimalAccount, please call usdc.mint(minimalAccount, AMOUNT).”
            // executeCallData = the top-level call that EntryPoint will execute on MinimalAccount.
            MinimalAccount.execute.selector,
            dest,
            value,
            functionData
        );
        PackedUserOperation memory packedUserOp = sendPackedUserOp //[FAIL: call to non-contract address 0x0000000000000000000000000000000000000000] testRecoverSignedOp() (gas: 5413733)
            .generateSignedUserOperation( // for an non contract address[mock deployment in helperconfig]
            executeCallData, //callData of execute function
            helperConfig.getConfig(), // config for required network
            address(minimalAccount)
        );

        /*helperConfig.getConfig() provides:

        entryPoint address

        signer’s private key

        account address*/
        /*PackedUserOperation is the struct that ERC-4337 uses to represent a “User Operation” (like a transaction, but with extra fields).

sendPackedUserOp.generateSignedUserOperation(...) is your helper function that:

Fills in the PackedUserOperation with fields like sender, callData, gas, etc.

Signs the operation with the owner’s private key and puts that signature in userOp.signature.

helperConfig.getConfig() gives the network-specific addresses (entryPoint, owner key, etc). */

        bytes32 userOperationHash = IEntryPoint(
            helperConfig.getConfig().entryPoint // this adr converted into IentryPoint so we can use getUserOpHas function
        ).getUserOpHash(packedUserOp);
        //  Generate a request Id - unique identifier for this request.
        //  The request ID is a hash over the content of the userOp (except the signature), the entrypoint and the chainid.
        //act
        address actualSigner = ECDSA.recover(
            userOperationHash.toEthSignedMessageHash(), //Then: ECDSA.recover() takes (hash, signature) and returns the EOA address that signed it.
            //actualSigner = address of the supposed signer.
            packedUserOp.signature
        );
        //assert
        assertEq(actualSigner, minimalAccount.owner());
    }

    function testValidationOfUserOp() public {
        //arrange

        address dest = address(usdc);
        uint256 value = 0;
        bytes memory functionData = abi.encodeWithSelector(
            ERC20Mock.mint.selector,
            address(minimalAccount),
            AMOUNT
        );
        bytes memory executeCallData = abi.encodeWithSelector(
            MinimalAccount.execute.selector,
            dest,
            value,
            functionData
        );
        PackedUserOperation memory packedUserOp = sendPackedUserOp
            .generateSignedUserOperation(
                executeCallData,
                helperConfig.getConfig(),
                address(minimalAccount)
            );
        bytes32 userOperationHash = IEntryPoint(
            helperConfig.getConfig().entryPoint
        ).getUserOpHash(packedUserOp);
        uint256 missingAccountFunds = 1e18;
        //act
        vm.prank(helperConfig.getConfig().entryPoint); //if passed anyother adr ---> [FAIL: MinimalAccount__NotFromEntryPoint()] testValidationOfUserOp() (gas: 65703)
        uint256 validationData = minimalAccount.validateUserOp(
            packedUserOp,
            userOperationHash,
            missingAccountFunds //[putting it 0 also passes --> then what thus prefund function doing?]
        );
        //assert
        assertEq(validationData, 0);
    }

    function testEntryPointCanExecuteCommands() public {
        // Arrange

        address dest = address(usdc);
        uint256 value = 0;
        bytes memory functionData = abi.encodeWithSelector(
            ERC20Mock.mint.selector,
            address(minimalAccount),
            AMOUNT
        );
        bytes memory executeCallData = abi.encodeWithSelector(
            MinimalAccount.execute.selector,
            dest,
            value,
            functionData
        );
        PackedUserOperation memory packedUserOp = sendPackedUserOp
            .generateSignedUserOperation( //sender != minimal account?
            executeCallData,
            helperConfig.getConfig(),
            address(minimalAccount)
        );
        // bytes32 userOperationHash = IEntryPoint(helperConfig.getConfig().entryPoint).getUserOpHash(packedUserOp);

        vm.deal(address(minimalAccount), 1e18);

        PackedUserOperation[] memory ops = new PackedUserOperation[](1);
        ops[0] = packedUserOp;

        // Act
        vm.prank(randomuser); // any random user can call the function from Entrypoint (the thing is we need to sign it)[signing method is defined in code logic of validateuser -->minimal account]
        IEntryPoint(helperConfig.getConfig().entryPoint).handleOps(
            ops,
            payable(randomuser)
        );

        // Assert
        assertEq(usdc.balanceOf(address(minimalAccount)), AMOUNT);
    }
}
