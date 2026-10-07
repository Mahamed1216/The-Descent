// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.30;

import {Test} from "forge-std/Test.sol";
import {IERC1271} from "@openzeppelin/contracts/interfaces/IERC1271.sol";
import {OwnedSmartWallet} from "./mocks/OwnedSmartWallet.sol";

/// The test wallet the server's chain suite signs in with: it accepts its owner's signatures and
/// nobody else's, so a sign-in it approves is one its owner made.
contract OwnedSmartWalletTest is Test {
    bytes4 internal constant MAGIC = IERC1271.isValidSignature.selector;

    function test_AcceptsItsOwnersSignatureAndNobodyElses() public {
        (address owner, uint256 ownerKey) = makeAddrAndKey("owner");
        (, uint256 strangerKey) = makeAddrAndKey("stranger");
        OwnedSmartWallet wallet = new OwnedSmartWallet(owner);
        bytes32 hash = keccak256("Sign in to The Descent.");

        (uint8 v, bytes32 r, bytes32 s) = vm.sign(ownerKey, hash);
        assertEq(wallet.isValidSignature(hash, abi.encodePacked(r, s, v)), MAGIC);

        (v, r, s) = vm.sign(strangerKey, hash);
        assertEq(wallet.isValidSignature(hash, abi.encodePacked(r, s, v)), bytes4(0xffffffff));
        assertEq(wallet.isValidSignature(hash, hex"1234"), bytes4(0xffffffff));
    }
}
