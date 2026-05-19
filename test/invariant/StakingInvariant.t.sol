// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {StdInvariant} from "forge-std/StdInvariant.sol";
import {Test} from "forge-std/Test.sol";
import {Staking} from "../../src/Staking.sol";
import {MockERC20} from "../mocks/MockERC20.sol";
import {Handler} from "./Handler.sol";

contract StakingInvariant is StdInvariant, Test {
    Staking staking;
    MockERC20 stakingToken;
    MockERC20 rewardToken;
    Handler handler;

    function setUp() public {
        stakingToken = new MockERC20("Stake", "STK");
        rewardToken = new MockERC20("Reward", "RWD");

        staking = new Staking(address(stakingToken), address(rewardToken));

        rewardToken.mint(address(this), 1_000_000 ether);
        rewardToken.approve(address(staking), type(uint256).max);

        staking.notifyRewardAmount(100_000 ether, 30 days);

        handler = new Handler(staking, stakingToken);

        targetContract(address(handler));
    }

    function invariant_totalSupplyMatchesAllUserBalances() public view {
        assertEq(staking.totalSupply(), handler.sumBalances());
    }

    function invariant_contractTokenBalanceMatchesSupply() public view {
        assertEq(stakingToken.balanceOf(address(staking)), staking.totalSupply());
    }

    function invariant_rewardPerTokenMonotonic() public view {
        assertGe(staking.rewardPerToken(), staking.rewardPerTokenStored());
    }

    function invariant_userBalancesNeverExceedSupply() public view {
        address[] memory actors = handler.getActors();

        for (uint256 i = 0; i < actors.length; ) {
            assertLe(staking.balances(actors[i]), staking.totalSupply());
            unchecked {
                ++i;
            }
        }
    }

    function invariant_earnedMatchesViewAfterSync() public {
        address[] memory actors = handler.getActors();

        for (uint256 i = 0; i < actors.length; ) {
            address actor = actors[i];
            uint256 before = staking.earned(actor);

            vm.prank(actor);
            assertGe(before, staking.rewards(actor));

            unchecked {
                ++i;
            }
        }
    }
}
