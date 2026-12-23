// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {RoyaltyNFT} from "../src/RoyaltyNFT.sol";

/// @notice Minimal Foundry cheatcode interface (subset actually used),
///         so this repo needs no forge-std dependency.
interface Vm {
    function prank(address msgSender) external;
    function expectRevert(bytes4 revertData) external;
    function expectRevert(bytes calldata revertData) external;
}

abstract contract MiniTest {
    Vm internal constant vm = Vm(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);

    function assertEq(uint256 a, uint256 b, string memory what) internal pure {
        require(a == b, what);
    }

    function assertTrue(bool cond, string memory what) internal pure {
        require(cond, what);
    }

    function bound(uint256 x, uint256 lo, uint256 hi) internal pure returns (uint256) {
        return lo + (x % (hi - lo + 1));
    }
}

contract RoyaltyNFTTest is MiniTest {
    RoyaltyNFT internal nft;

    address internal creator = address(0xC0FFEE); // royalty receiver
    address internal alice = address(0xA11CE);
    address internal bob = address(0xB0B);
    address internal outsider = address(0xDEAD);

    function setUp() public {
        // Test contract is contractOwner; 5% royalty to creator.
        nft = new RoyaltyNFT("Royalty Cats", "RCAT", creator, 500);
    }

    // --- Mint / ownership -----------------------------------------------------

    function test_MintAssignsSequentialIds() public {
        uint256 id1 = nft.mint(alice);
        uint256 id2 = nft.mint(bob);
        assertEq(id1, 1, "first id");
        assertEq(id2, 2, "second id");
        assertTrue(nft.ownerOf(id1) == alice, "alice owns 1");
        assertTrue(nft.ownerOf(id2) == bob, "bob owns 2");
        assertEq(nft.balanceOf(alice), 1, "alice balance");
        assertEq(nft.totalMinted(), 2, "total minted");
    }

    function test_MintToZeroAddressReverts() public {
        vm.expectRevert(RoyaltyNFT.ZeroAddress.selector);
        nft.mint(address(0));
    }

    function test_OwnerOfNonexistentReverts() public {
        vm.expectRevert(abi.encodeWithSelector(RoyaltyNFT.TokenDoesNotExist.selector, 42));
        nft.ownerOf(42);
    }

    // --- Transfers --------------------------------------------------------------

    function test_OwnerCanTransfer() public {
        uint256 id = nft.mint(alice);
        vm.prank(alice);
        nft.transferFrom(alice, bob, id);
        assertTrue(nft.ownerOf(id) == bob, "bob now owns");
        assertEq(nft.balanceOf(alice), 0, "alice empty");
        assertEq(nft.balanceOf(bob), 1, "bob has one");
    }

    function test_ApprovedAddressCanTransferAndApprovalClears() public {
        uint256 id = nft.mint(alice);
        vm.prank(alice);
        nft.approve(bob, id);
        vm.prank(bob);
        nft.transferFrom(alice, bob, id);
        assertTrue(nft.getApproved(id) == address(0), "approval cleared");

        // The stale approval cannot move it again.
        vm.prank(bob);
        nft.transferFrom(bob, alice, id); // bob is owner now, fine
        vm.prank(bob);
        vm.expectRevert(RoyaltyNFT.NotAuthorized.selector);
        nft.transferFrom(alice, bob, id);
    }

    function test_UnauthorizedTransferReverts() public {
        uint256 id = nft.mint(alice);
        vm.prank(outsider);
        vm.expectRevert(RoyaltyNFT.NotAuthorized.selector);
        nft.transferFrom(alice, outsider, id);
    }

    function test_TransferFromWrongOwnerReverts() public {
        uint256 id = nft.mint(alice);
        vm.prank(bob);
        vm.expectRevert(RoyaltyNFT.NotTokenOwner.selector);
        nft.transferFrom(bob, bob, id);
    }

    function test_OnlyOwnerCanApprove() public {
        uint256 id = nft.mint(alice);
        vm.prank(outsider);
        vm.expectRevert(RoyaltyNFT.NotTokenOwner.selector);
        nft.approve(outsider, id);
    }

    // --- EIP-2981 royalty ---------------------------------------------------------

    function test_RoyaltyInfoFivePercent() public {
        uint256 id = nft.mint(alice);
        (address receiver, uint256 amount) = nft.royaltyInfo(id, 10 ether);
        assertTrue(receiver == creator, "royalty receiver");
        assertEq(amount, 0.5 ether, "5% of 10 ether");
    }

    function test_RoyaltyInfoRoundsDown() public {
        uint256 id = nft.mint(alice);
        // 5% of 199 wei = 9.95 -> 9
        (, uint256 amount) = nft.royaltyInfo(id, 199);
        assertEq(amount, 9, "floor rounding");
        (, uint256 zero) = nft.royaltyInfo(id, 0);
        assertEq(zero, 0, "zero price, zero royalty");
    }

    function test_RoyaltyInfoNonexistentTokenReverts() public {
        vm.expectRevert(abi.encodeWithSelector(RoyaltyNFT.TokenDoesNotExist.selector, 123));
        nft.royaltyInfo(123, 1 ether);
    }

    function test_SetRoyaltyByContractOwner() public {
        uint256 id = nft.mint(alice);
        nft.setRoyalty(bob, 1000); // 10% to bob; test contract is owner
        (address receiver, uint256 amount) = nft.royaltyInfo(id, 10 ether);
        assertTrue(receiver == bob, "new receiver");
        assertEq(amount, 1 ether, "10% of 10 ether");
    }

    function test_SetRoyaltyByNonOwnerReverts() public {
        vm.prank(outsider);
        vm.expectRevert(RoyaltyNFT.NotContractOwner.selector);
        nft.setRoyalty(outsider, 9000);
    }

    function test_RoyaltyFeeAbove100PercentReverts() public {
        vm.expectRevert(abi.encodeWithSelector(RoyaltyNFT.InvalidRoyaltyFee.selector, uint96(10_001)));
        nft.setRoyalty(creator, 10_001);
        vm.expectRevert(abi.encodeWithSelector(RoyaltyNFT.InvalidRoyaltyFee.selector, uint96(10_001)));
        new RoyaltyNFT("X", "X", creator, 10_001);
    }

    function testFuzz_RoyaltyNeverExceedsSalePrice(uint256 salePrice) public {
        salePrice = bound(salePrice, 0, 1_000_000 ether);
        uint256 id = nft.mint(alice);
        (, uint256 amount) = nft.royaltyInfo(id, salePrice);
        assertTrue(amount <= salePrice, "royalty <= price");
        assertEq(amount, (salePrice * 500) / 10_000, "exact 5% floor");
    }

    // --- ERC-165 -------------------------------------------------------------------

    function test_SupportsInterface() public view {
        assertTrue(nft.supportsInterface(0x01ffc9a7), "ERC165");
        assertTrue(nft.supportsInterface(0x80ac58cd), "ERC721");
        assertTrue(nft.supportsInterface(0x2a55205a), "ERC2981");
        assertTrue(!nft.supportsInterface(0xffffffff), "invalid id per ERC165");
        assertTrue(!nft.supportsInterface(0x12345678), "unknown id");
    }
}
