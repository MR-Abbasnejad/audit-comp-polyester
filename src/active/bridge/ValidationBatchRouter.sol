// SPDX-License-Identifier: MIT
pragma solidity 0.8.22;

import "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import "@openzeppelin/contracts-upgradeable/utils/cryptography/EIP712Upgradeable.sol";

interface IValidationBatchEndpoint {
  function validateRequestByRouter(address validator, uint256 requestId, bool accept, uint16 reasonCode) external returns (bool);
}

contract ValidationBatchRouter is EIP712Upgradeable {
  uint256 private constant BITMAP_WORD_SIZE = 256;
  bytes32 public constant VALIDATION_VOTE_TYPEHASH = keccak256("ValidationVote(uint256 requestId,bool accept,uint256 deadline,uint16 reasonCode)");

  struct ValidationVote {
    uint256 requestId;
    bool accept;
    uint256 deadline;
    uint16 reasonCode;
    bytes signature;
  }

  IValidationBatchEndpoint public endpoint;

  event ValidationBatchProcessed(address indexed caller, bool requireSuccess, uint256 votesCount, uint256 successCount, uint256[] successBitmap);

  error InvalidEndpointAddress();
  error ExpiredDeadline();
  error InvalidSignature();
  error ValidationVoteNotApplied(uint256 requestId, address validator);

  /// @custom:oz-upgrades-unsafe-allow constructor
  constructor() {
    _disableInitializers();
  }

  function ValidationBatchRouterInit(IValidationBatchEndpoint _endpoint) external initializer {
    if (address(_endpoint) == address(0)) revert InvalidEndpointAddress();
    __EIP712_init("ValidationBatchRouter", "1.0.0");
    endpoint = _endpoint;
  }

  function validateRequestsBySig(ValidationVote[] calldata votes, bool requireSuccess) external returns (uint256[] memory successBitmap) {
    uint256 votesCount = votes.length;
    uint256 successCount;

    if (!requireSuccess) {
      successBitmap = new uint256[]((votesCount + BITMAP_WORD_SIZE - 1) / BITMAP_WORD_SIZE);
    }

    for (uint256 i = 0; i < votesCount; ) {
      bool success = _validateRequestBySig(votes[i], requireSuccess);
      if (success) {
        unchecked {
          ++successCount;
        }

        if (!requireSuccess) {
          successBitmap[i / BITMAP_WORD_SIZE] |= uint256(1) << (i % BITMAP_WORD_SIZE);
        }
      }

      unchecked {
        ++i;
      }
    }

    if (requireSuccess) {
      successBitmap = new uint256[](0);
    }

    emit ValidationBatchProcessed(msg.sender, requireSuccess, votesCount, successCount, successBitmap);
  }

  function _validateRequestBySig(ValidationVote calldata vote, bool revertOnFailure) private returns (bool) {
    if (block.timestamp > vote.deadline) {
      if (revertOnFailure) revert ExpiredDeadline();
      return false;
    }

    address validator = _recoverValidationSigner(vote, revertOnFailure);
    if (validator == address(0)) return false;

    bool applied = endpoint.validateRequestByRouter(validator, vote.requestId, vote.accept, vote.reasonCode);
    if (!applied && revertOnFailure) {
      revert ValidationVoteNotApplied(vote.requestId, validator);
    }

    return applied;
  }

  function _recoverValidationSigner(ValidationVote calldata vote, bool revertOnFailure) private view returns (address validator) {
    bytes32 digest_ = _hashTypedDataV4(keccak256(abi.encode(VALIDATION_VOTE_TYPEHASH, vote.requestId, vote.accept, vote.deadline, vote.reasonCode)));
    ECDSA.RecoverError recoverError;
    bytes32 errorArg;
    (validator, recoverError, errorArg) = ECDSA.tryRecover(digest_, vote.signature);

    if (recoverError != ECDSA.RecoverError.NoError) {
      if (revertOnFailure) revert InvalidSignature();
      return address(0);
    }
  }
}
