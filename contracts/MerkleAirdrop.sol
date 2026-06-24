// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title Minimal ERC20 transfer surface
/// @notice Keeps the airdrop self-contained without external imports.
interface IERC20 {
    /// @notice Moves tokens from the caller to a recipient.
    function transfer(address to, uint256 amount) external returns (bool);

    /// @notice Returns the token balance of an account.
    function balanceOf(address account) external view returns (uint256);
}

/// @title MerkleAirdrop
/// @notice Distributes tokens once per Merkle leaf.
/// @dev Leaf encoding is keccak256(abi.encode(index, account, amount)).
contract MerkleAirdrop {
    /// @notice Token distributed by claims.
    IERC20 public immutable token;

    /// @notice Current Merkle root for the claim set.
    bytes32 public merkleRoot;

    /// @notice Address allowed to rotate roots and manage the window.
    address public admin;

    /// @notice Unix timestamp when claims open.
    uint64 public claimStart;

    /// @notice Unix timestamp when claims close.
    uint64 public claimDeadline;

    /// @notice Pause switch controlled by the admin.
    bool public paused;

    /// @notice Total amount claimed through this contract.
    uint256 public totalClaimed;

    /// @dev Tracks whether a leaf index has been consumed.
    mapping(uint256 => bool) private _claimed;

    /// @notice Emitted when a claim succeeds.
    event Claimed(uint256 indexed index, address indexed account, uint256 amount);

    /// @notice Emitted when the admin rotates the Merkle root.
    event MerkleRootUpdated(bytes32 indexed previousRoot, bytes32 indexed newRoot);

    /// @notice Emitted when admin control moves to a new address.
    event AdminUpdated(address indexed previousAdmin, address indexed newAdmin);

    /// @notice Emitted when the claim window changes.
    event ClaimWindowUpdated(
        uint64 previousStart,
        uint64 previousDeadline,
        uint64 newStart,
        uint64 newDeadline
    );

    /// @notice Emitted when the pause switch changes.
    event PausedSet(bool paused);

    /// @notice Emitted when the admin recovers remaining tokens.
    event TokenRecovered(address indexed to, uint256 amount);

    /// @notice A required address was zero.
    error ZeroAddress();

    /// @notice A zero amount was supplied.
    error ZeroAmount();

    /// @notice The Merkle root is unset.
    error RootNotSet();

    /// @notice The claim window is not strictly increasing.
    error InvalidClaimWindow();

    /// @notice The caller is not the admin.
    error NotAdmin();

    /// @notice Claims are currently paused.
    error ClaimsPaused();

    /// @notice The current time is outside the claim window.
    error ClaimWindowClosed();

    /// @notice The leaf index has already been consumed.
    error AlreadyClaimed();

    /// @notice The supplied proof does not match the stored root.
    error InvalidProof();

    /// @notice Array lengths differ in a batch call.
    error LengthMismatch();

    /// @notice The token transfer returned false.
    error TransferFailed();

    /// @notice Recovery is blocked until the claim deadline passes.
    error RecoverTooEarly();

    /// @notice The contract holds no recoverable token balance.
    error NothingToRecover();

    /// @notice The requested recovery exceeds the token balance.
    error InsufficientBalance();

    /// @notice A batch call contained no entries.
    error EmptyBatch();

    /// @dev Restricts a function to the current admin.
    modifier onlyAdmin() {
        if (msg.sender != admin) revert NotAdmin();
        _;
    }

    /// @notice Deploys the airdrop with token, root, admin, and window.
    /// @param token_ Token contract used for transfers.
    /// @param root_ Initial Merkle root.
    /// @param admin_ Initial admin address.
    /// @param start_ Unix timestamp when claims open.
    /// @param deadline_ Unix timestamp when claims close.
    constructor(
        address token_,
        bytes32 root_,
        address admin_,
        uint64 start_,
        uint64 deadline_
    ) {
        if (token_ == address(0) || admin_ == address(0)) revert ZeroAddress();
        if (root_ == bytes32(0)) revert RootNotSet();
        if (start_ >= deadline_) revert InvalidClaimWindow();

        token = IERC20(token_);
        merkleRoot = root_;
        admin = admin_;
        claimStart = start_;
        claimDeadline = deadline_;

        emit MerkleRootUpdated(bytes32(0), root_);
        emit AdminUpdated(address(0), admin_);
        emit ClaimWindowUpdated(0, 0, start_, deadline_);
    }

    /// @notice Computes the leaf for one recipient and amount.
    /// @param index Unique claim index in the Merkle tree.
    /// @param account Recipient bound to the leaf.
    /// @param amount Token amount bound to the leaf.
    /// @return leaf Hash committed in the tree.
    function computeLeaf(
        uint256 index,
        address account,
        uint256 amount
    ) public pure returns (bytes32 leaf) {
        leaf = keccak256(abi.encode(index, account, amount));
    }

    /// @notice Verifies a proof against the current Merkle root.
    /// @param proof Sibling hashes from leaf to root.
    /// @param leaf Leaf hash to verify.
    /// @return valid True when the proof resolves to the stored root.
    function verifyProof(
        bytes32[] calldata proof,
        bytes32 leaf
    ) public view returns (bool valid) {
        valid = _verify(proof, leaf, merkleRoot);
    }

    /// @notice Checks whether an account could claim a leaf now.
    /// @param index Unique claim index.
    /// @param account Recipient bound to the leaf.
    /// @param amount Token amount bound to the leaf.
    /// @param proof Sibling hashes from leaf to root.
    /// @return valid True when the leaf is unclaimed and the proof matches.
    function verifyClaim(
        uint256 index,
        address account,
        uint256 amount,
        bytes32[] calldata proof
    ) external view returns (bool valid) {
        if (_claimed[index]) return false;
        bytes32 leaf = computeLeaf(index, account, amount);
        valid = _verify(proof, leaf, merkleRoot);
    }

    /// @notice Returns whether a leaf index has been consumed.
    /// @param index Unique claim index.
    /// @return claimed True when the index has been claimed.
    function isClaimed(uint256 index) external view returns (bool claimed) {
        claimed = _claimed[index];
    }

    /// @notice Returns the token balance held by the contract.
    /// @return balance Current token balance.
    function remainingBalance() external view returns (uint256 balance) {
        balance = token.balanceOf(address(this));
    }

    /// @notice Claims tokens for the caller using a Merkle proof.
    /// @param index Unique claim index.
    /// @param amount Token amount bound to the leaf.
    /// @param proof Sibling hashes from leaf to root.
    function claim(
        uint256 index,
        uint256 amount,
        bytes32[] calldata proof
    ) external {
        _claim(index, amount, proof);
    }

    /// @notice Claims several leaves in one transaction.
    /// @dev Reverts the whole batch when any entry fails.
    /// @param indices Unique claim indices.
    /// @param amounts Token amounts bound to each leaf.
    /// @param proofs Proofs aligned with indices and amounts.
    function claimBatch(
        uint256[] calldata indices,
        uint256[] calldata amounts,
        bytes32[][] calldata proofs
    ) external {
        if (indices.length == 0) revert EmptyBatch();
        if (
            indices.length != amounts.length ||
            indices.length != proofs.length
        ) revert LengthMismatch();

        for (uint256 i = 0; i < indices.length; i++) {
            _claim(indices[i], amounts[i], proofs[i]);
        }
    }

    /// @notice Rotates the Merkle root.
    /// @dev Existing claimed indices remain consumed.
    /// @param newRoot Replacement root.
    function setMerkleRoot(bytes32 newRoot) external onlyAdmin {
        if (newRoot == bytes32(0)) revert RootNotSet();
        bytes32 previousRoot = merkleRoot;
        merkleRoot = newRoot;
        emit MerkleRootUpdated(previousRoot, newRoot);
    }

    /// @notice Updates the claim window.
    /// @param newStart Unix timestamp when claims open.
    /// @param newDeadline Unix timestamp when claims close.
    function setClaimWindow(
        uint64 newStart,
        uint64 newDeadline
    ) external onlyAdmin {
        if (newStart >= newDeadline) revert InvalidClaimWindow();
        uint64 previousStart = claimStart;
        uint64 previousDeadline = claimDeadline;
        claimStart = newStart;
        claimDeadline = newDeadline;
        emit ClaimWindowUpdated(
            previousStart,
            previousDeadline,
            newStart,
            newDeadline
        );
    }

    /// @notice Pauses or resumes claims.
    /// @param status True to pause claims.
    function setPaused(bool status) external onlyAdmin {
        paused = status;
        emit PausedSet(status);
    }

    /// @notice Transfers admin control.
    /// @param newAdmin Address that will receive admin rights.
    function transferAdmin(address newAdmin) external onlyAdmin {
        if (newAdmin == address(0)) revert ZeroAddress();
        address previousAdmin = admin;
        admin = newAdmin;
        emit AdminUpdated(previousAdmin, newAdmin);
    }

    /// @notice Recovers tokens after the claim deadline.
    /// @param to Recipient of recovered tokens.
    /// @param amount Token amount to recover.
    function recoverToken(address to, uint256 amount) external onlyAdmin {
        if (to == address(0)) revert ZeroAddress();
        if (amount == 0) revert ZeroAmount();
        if (block.timestamp <= claimDeadline) revert RecoverTooEarly();

        uint256 balance = token.balanceOf(address(this));
        if (balance == 0) revert NothingToRecover();
        if (amount > balance) revert InsufficientBalance();
        if (!token.transfer(to, amount)) revert TransferFailed();

        emit TokenRecovered(to, amount);
    }

    /// @dev Shared claim path for single and batch claims.
    function _claim(
        uint256 index,
        uint256 amount,
        bytes32[] calldata proof
    ) internal {
        if (paused) revert ClaimsPaused();
        if (block.timestamp < claimStart || block.timestamp > claimDeadline) {
            revert ClaimWindowClosed();
        }
        if (amount == 0) revert ZeroAmount();
        if (_claimed[index]) revert AlreadyClaimed();

        bytes32 leaf = computeLeaf(index, msg.sender, amount);
        if (!_verify(proof, leaf, merkleRoot)) revert InvalidProof();

        _claimed[index] = true;
        totalClaimed += amount;

        emit Claimed(index, msg.sender, amount);

        if (!token.transfer(msg.sender, amount)) revert TransferFailed();
    }

    /// @dev Walks a proof using sorted pair hashing.
    function _verify(
        bytes32[] calldata proof,
        bytes32 leaf,
        bytes32 root
    ) internal pure returns (bool) {
        bytes32 computed = leaf;

        for (uint256 i = 0; i < proof.length; i++) {
            bytes32 sibling = proof[i];
            if (computed <= sibling) {
                computed = keccak256(abi.encodePacked(computed, sibling));
            } else {
                computed = keccak256(abi.encodePacked(sibling, computed));
            }
        }

        return computed == root;
    }
}
