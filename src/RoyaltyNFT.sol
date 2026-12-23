// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

/// @title RoyaltyNFT
/// @notice Minimal ERC-721 (mint / transfer / approve) with EIP-2981 royalty
///         signalling and ERC-165 interface detection.
/// @dev Written from scratch, no external dependencies. Not audited.
///      Simplifications vs a full ERC-721: no safeTransferFrom receiver
///      check, no operator approvals (setApprovalForAll), no enumeration,
///      no metadata/tokenURI. EIP-2981 only *signals* the royalty; paying
///      it is up to marketplaces, exactly as the standard intends.
contract RoyaltyNFT {
    string public name;
    string public symbol;

    address public immutable contractOwner;
    address public royaltyReceiver;
    uint96 public royaltyFeeBps; // basis points, e.g. 500 = 5%

    uint256 public totalMinted;
    mapping(uint256 => address) private _ownerOf;
    mapping(address => uint256) public balanceOf;
    mapping(uint256 => address) public getApproved;

    event Transfer(address indexed from, address indexed to, uint256 indexed tokenId);
    event Approval(address indexed owner, address indexed approved, uint256 indexed tokenId);
    event RoyaltyUpdated(address indexed receiver, uint96 feeBps);

    error NotContractOwner();
    error ZeroAddress();
    error TokenDoesNotExist(uint256 tokenId);
    error NotTokenOwner();
    error NotAuthorized();
    error InvalidRoyaltyFee(uint96 feeBps);

    // ERC-165 interface ids
    bytes4 internal constant ERC165_ID = 0x01ffc9a7;
    bytes4 internal constant ERC721_ID = 0x80ac58cd;
    bytes4 internal constant ERC2981_ID = 0x2a55205a;

    constructor(string memory name_, string memory symbol_, address royaltyReceiver_, uint96 royaltyFeeBps_) {
        if (royaltyReceiver_ == address(0)) revert ZeroAddress();
        if (royaltyFeeBps_ > 10_000) revert InvalidRoyaltyFee(royaltyFeeBps_);
        name = name_;
        symbol = symbol_;
        contractOwner = msg.sender;
        royaltyReceiver = royaltyReceiver_;
        royaltyFeeBps = royaltyFeeBps_;
    }

    // --- ERC-165 ------------------------------------------------------------

    function supportsInterface(bytes4 interfaceId) external pure returns (bool) {
        return interfaceId == ERC165_ID || interfaceId == ERC721_ID || interfaceId == ERC2981_ID;
    }

    // --- EIP-2981 -------------------------------------------------------------

    /// @notice Royalty owed on a sale, per EIP-2981.
    /// @dev Same rate for every token (collection-wide royalty). The token
    ///      must exist; marketplaces are expected to honour the result.
    function royaltyInfo(uint256 tokenId, uint256 salePrice)
        external
        view
        returns (address receiver, uint256 royaltyAmount)
    {
        if (_ownerOf[tokenId] == address(0)) revert TokenDoesNotExist(tokenId);
        receiver = royaltyReceiver;
        royaltyAmount = (salePrice * royaltyFeeBps) / 10_000;
    }

    function setRoyalty(address receiver, uint96 feeBps) external {
        if (msg.sender != contractOwner) revert NotContractOwner();
        if (receiver == address(0)) revert ZeroAddress();
        if (feeBps > 10_000) revert InvalidRoyaltyFee(feeBps);
        royaltyReceiver = receiver;
        royaltyFeeBps = feeBps;
        emit RoyaltyUpdated(receiver, feeBps);
    }

    // --- ERC-721 core -----------------------------------------------------------

    function ownerOf(uint256 tokenId) public view returns (address) {
        address owner = _ownerOf[tokenId];
        if (owner == address(0)) revert TokenDoesNotExist(tokenId);
        return owner;
    }

    /// @notice Mint the next sequential token id to `to`.
    /// @dev Permissionless on purpose for this learning contract; a real
    ///      collection would gate or price minting.
    function mint(address to) external returns (uint256 tokenId) {
        if (to == address(0)) revert ZeroAddress();
        tokenId = ++totalMinted; // ids start at 1
        _ownerOf[tokenId] = to;
        balanceOf[to] += 1;
        emit Transfer(address(0), to, tokenId);
    }

    function approve(address approved, uint256 tokenId) external {
        address owner = ownerOf(tokenId);
        if (msg.sender != owner) revert NotTokenOwner();
        getApproved[tokenId] = approved;
        emit Approval(owner, approved, tokenId);
    }

    function transferFrom(address from, address to, uint256 tokenId) external {
        if (to == address(0)) revert ZeroAddress();
        address owner = ownerOf(tokenId);
        if (owner != from) revert NotTokenOwner();
        if (msg.sender != from && msg.sender != getApproved[tokenId]) revert NotAuthorized();
        getApproved[tokenId] = address(0); // approval does not survive transfer
        balanceOf[from] -= 1;
        balanceOf[to] += 1;
        _ownerOf[tokenId] = to;
        emit Transfer(from, to, tokenId);
    }
}
