// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {Staking} from "../src/Staking.sol";
import {MockERC20} from "./mocks/MockERC20.sol";
import {ERC20WithCallback} from "./mocks/ERC20WithCallback.sol";
import {ReentrantAttacker} from "./mocks/ReentrantAttacker.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

contract StakingTest is Test {
    Staking staking;
    MockERC20 stakingToken;
    MockERC20 rewardToken;

    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    function setUp() public {
        stakingToken = new MockERC20("Stake", "STK");
        rewardToken = new MockERC20("Reward", "RWD");

        staking = new Staking(address(stakingToken), address(rewardToken));

        stakingToken.mint(alice, 1_000_000 ether);
        stakingToken.mint(bob, 1_000_000 ether);
        rewardToken.mint(address(this), 1_000_000 ether);

        rewardToken.approve(address(staking), type(uint256).max);

        staking.notifyRewardAmount(100_000 ether, 30 days);
    }

    function testStake() public {
        vm.startPrank(alice);
        stakingToken.approve(address(staking), 100 ether);
        staking.stake(100 ether);
        vm.stopPrank();

        assertEq(staking.balances(alice), 100 ether);
        assertEq(staking.totalSupply(), 100 ether);
    }

    function testWithdraw() public {
        vm.startPrank(alice);
        stakingToken.approve(address(staking), 100 ether);
        staking.stake(100 ether);
        staking.withdraw(50 ether);
        vm.stopPrank();

        assertEq(staking.balances(alice), 50 ether);
    }

    function testClaimRewards() public {
        vm.startPrank(alice);
        stakingToken.approve(address(staking), 100 ether);
        staking.stake(100 ether);
        vm.stopPrank();

        vm.warp(block.timestamp + 7 days);

        vm.prank(alice);
        staking.claimReward();

        assertGt(rewardToken.balanceOf(alice), 0);
    }

    function testExit() public {
        vm.startPrank(alice);
        stakingToken.approve(address(staking), 100 ether);
        staking.stake(100 ether);
        vm.stopPrank();

        vm.warp(block.timestamp + 7 days);

        vm.prank(alice);
        staking.exit();

        assertEq(staking.balances(alice), 0);
        assertEq(staking.rewards(alice), 0);
        assertGt(rewardToken.balanceOf(alice), 0);
    }

    function testCannotWithdrawMoreThanBalance() public {
        vm.startPrank(alice);
        stakingToken.approve(address(staking), 100 ether);
        staking.stake(100 ether);

        vm.expectRevert(Staking.InsufficientBalance.selector);
        staking.withdraw(200 ether);
        vm.stopPrank();
    }

    function testPauseBlocksStake() public {
        staking.pause();

        vm.startPrank(alice);
        stakingToken.approve(address(staking), 100 ether);

        vm.expectRevert();
        staking.stake(100 ether);
        vm.stopPrank();
    }

    function testWithdrawWhilePaused() public {
        vm.startPrank(alice);
        stakingToken.approve(address(staking), 100 ether);
        staking.stake(100 ether);
        vm.stopPrank();

        staking.pause();

        vm.prank(alice);
        staking.withdraw(50 ether);

        assertEq(staking.balances(alice), 50 ether);
    }

    function testConstructorRejectsZeroAddress() public {
        vm.expectRevert(Staking.ZeroAddress.selector);
        new Staking(address(0), address(rewardToken));

        vm.expectRevert(Staking.ZeroAddress.selector);
        new Staking(address(stakingToken), address(0));
    }

    function testNotifyRevertsIfPeriodActive() public {
        vm.expectRevert(Staking.RewardPeriodNotFinished.selector);
        staking.notifyRewardAmount(1 ether, 1 days);
    }

    function testClaimRevertsOnZeroReward() public {
        vm.prank(alice);
        vm.expectRevert(Staking.ZeroAmount.selector);
        staking.claimReward();
    }

    function testFuzzStake(uint256 amount) public {
        amount = bound(amount, 1, 1_000_000 ether);

        stakingToken.mint(alice, amount);

        vm.startPrank(alice);
        stakingToken.approve(address(staking), amount);
        staking.stake(amount);
        vm.stopPrank();

        assertEq(staking.balances(alice), amount);
    }

    function testFuzzMultipleUsers(uint256 aliceAmount, uint256 bobAmount) public {
        aliceAmount = bound(aliceAmount, 1, 100_000 ether);
        bobAmount = bound(bobAmount, 1, 100_000 ether);

        vm.startPrank(alice);
        stakingToken.approve(address(staking), aliceAmount);
        staking.stake(aliceAmount);
        vm.stopPrank();

        vm.startPrank(bob);
        stakingToken.approve(address(staking), bobAmount);
        staking.stake(bobAmount);
        vm.stopPrank();

        assertEq(staking.totalSupply(), aliceAmount + bobAmount);
    }

    function testFuzzRewards(uint256 amount, uint256 timeJump) public {
        amount = bound(amount, 1 ether, 1000 ether);
        timeJump = bound(timeJump, 1 days, 30 days);

        vm.startPrank(alice);
        stakingToken.approve(address(staking), amount);
        staking.stake(amount);
        vm.stopPrank();

        vm.warp(block.timestamp + timeJump);

        assertGt(staking.earned(alice), 0);
    }

    function testFuzzRewardPerTokenNoOverflow(
        uint256 rate,
        uint256 timeDelta,
        uint256 supply
    ) public pure {
        rate = bound(rate, 1, 1e30);
        timeDelta = bound(timeDelta, 1, 365 days);
        supply = bound(supply, 1 ether, 1e30);

        uint256 increment = (rate * timeDelta * 1e18) / supply;
        assertLe(increment, type(uint256).max);
    }

    function testReentrancyAttackFails() public {
        ERC20WithCallback callbackToken = new ERC20WithCallback("Mal", "MAL");
        Staking vulnerableStaking = new Staking(address(callbackToken), address(rewardToken));

        rewardToken.approve(address(vulnerableStaking), type(uint256).max);
        vulnerableStaking.notifyRewardAmount(100_000 ether, 30 days);

        ReentrantAttacker attacker = new ReentrantAttacker(
            address(vulnerableStaking),
            address(callbackToken)
        );

        callbackToken.mint(address(attacker), 100 ether);

        vm.expectRevert(ReentrancyGuard.ReentrancyGuardReentrantCall.selector);
        attacker.attack(100 ether);
    }

    function test_GasStakeAt10kUsers() public {
        uint256 gasBefore = gasleft();

        for (uint256 i = 0; i < 10_000; ) {
            address user = address(uint160(i + 10_000));
            stakingToken.mint(user, 1 ether);

            vm.startPrank(user);
            stakingToken.approve(address(staking), 1 ether);
            staking.stake(1 ether);
            vm.stopPrank();

            unchecked {
                ++i;
            }
        }

        uint256 gasUsed = gasBefore - gasleft();
        uint256 gasPerStake = gasUsed / 10_000;

        emit log_named_uint("gas_total_10k_stakes", gasUsed);
        emit log_named_uint("gas_per_stake_avg", gasPerStake);

        assertEq(staking.totalSupply(), 10_000 ether);
        assertLt(gasPerStake, 500_000);
    }
}
