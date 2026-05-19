// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";

contract Staking is Ownable, ReentrancyGuard, Pausable {
    using SafeERC20 for IERC20;

    error ZeroAmount();
    error ZeroAddress();
    error InsufficientBalance();
    error RewardAmountZero();
    error DurationZero();
    error RewardPeriodNotFinished();

    IERC20 public immutable stakingToken;
    IERC20 public immutable rewardToken;

    uint256 public totalSupply;
    mapping(address => uint256) public balances;

    uint256 public rewardRate;
    uint256 public rewardPerTokenStored;
    uint256 public lastUpdateTime;
    uint256 public finishAt;

    mapping(address => uint256) public userRewardPerTokenPaid;
    mapping(address => uint256) public rewards;

    event Staked(address indexed user, uint256 amount);
    event Withdrawn(address indexed user, uint256 amount);
    event RewardPaid(address indexed user, uint256 reward);
    event RewardAdded(uint256 amount, uint256 duration);
    event Exited(address indexed user, uint256 withdrawn, uint256 reward);

    constructor(address _stakingToken, address _rewardToken) Ownable(msg.sender) {
        if (_stakingToken == address(0) || _rewardToken == address(0)) {
            revert ZeroAddress();
        }
        stakingToken = IERC20(_stakingToken);
        rewardToken = IERC20(_rewardToken);
    }

    modifier updateReward(address account) {
        rewardPerTokenStored = rewardPerToken();
        lastUpdateTime = lastTimeRewardApplicable();

        if (account != address(0)) {
            rewards[account] = earned(account);
            userRewardPerTokenPaid[account] = rewardPerTokenStored;
        }

        _;
    }

    function lastTimeRewardApplicable() public view returns (uint256) {
        return block.timestamp < finishAt ? block.timestamp : finishAt;
    }

    function rewardPerToken() public view returns (uint256) {
        if (totalSupply == 0) {
            return rewardPerTokenStored;
        }

        uint256 timeDelta = lastTimeRewardApplicable() - lastUpdateTime;
        return rewardPerTokenStored
            + ((rewardRate * timeDelta * 1e18) / totalSupply);
    }

    function earned(address account) public view returns (uint256) {
        return ((balances[account]
                    * (rewardPerToken() - userRewardPerTokenPaid[account]))
                / 1e18) + rewards[account];
    }

    function stake(uint256 amount)
        external
        nonReentrant
        whenNotPaused
        updateReward(msg.sender)
    {
        if (amount == 0) revert ZeroAmount();

        totalSupply += amount;
        balances[msg.sender] += amount;

        stakingToken.safeTransferFrom(msg.sender, address(this), amount);

        emit Staked(msg.sender, amount);
    }

    function withdraw(uint256 amount)
        external
        nonReentrant
        updateReward(msg.sender)
    {
        _withdraw(msg.sender, amount);
    }

    function claimReward() external nonReentrant updateReward(msg.sender) {
        _claimReward(msg.sender, rewards[msg.sender]);
    }

    function exit() external nonReentrant updateReward(msg.sender) {
        uint256 balance = balances[msg.sender];
        uint256 reward = rewards[msg.sender];

        if (balance > 0) {
            _withdraw(msg.sender, balance);
        }
        if (reward > 0) {
            _claimReward(msg.sender, reward);
        }

        emit Exited(msg.sender, balance, reward);
    }

    function notifyRewardAmount(uint256 amount, uint256 duration)
        external
        onlyOwner
        updateReward(address(0))
    {
        if (amount == 0) revert RewardAmountZero();
        if (duration == 0) revert DurationZero();
        if (block.timestamp < finishAt) revert RewardPeriodNotFinished();

        rewardRate = amount / duration;
        finishAt = block.timestamp + duration;
        lastUpdateTime = block.timestamp;

        rewardToken.safeTransferFrom(msg.sender, address(this), amount);

        emit RewardAdded(amount, duration);
    }

    function pause() external onlyOwner {
        _pause();
    }

    function unpause() external onlyOwner {
        _unpause();
    }

    function _withdraw(address account, uint256 amount) private {
        if (amount == 0) revert ZeroAmount();

        uint256 balance = balances[account];
        if (balance < amount) revert InsufficientBalance();

        balances[account] = balance - amount;
        totalSupply -= amount;

        stakingToken.safeTransfer(account, amount);

        emit Withdrawn(account, amount);
    }

    function _claimReward(address account, uint256 reward) private {
        if (reward == 0) revert ZeroAmount();

        rewards[account] = 0;

        rewardToken.safeTransfer(account, reward);

        emit RewardPaid(account, reward);
    }
}
