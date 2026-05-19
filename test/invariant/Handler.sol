// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {Staking} from "../../src/Staking.sol";
import {MockERC20} from "../mocks/MockERC20.sol";

contract Handler is Test {
    uint256 internal constant MAX_ACTORS = 10_000;

    Staking public staking;
    MockERC20 public stakingToken;

    address[] internal actors;
    mapping(address => bool) internal knownActor;

    constructor(Staking _staking, MockERC20 _stakingToken) {
        staking = _staking;
        stakingToken = _stakingToken;
    }

    function stake(uint256 amount, uint256 actorSeed) public {
        amount = bound(amount, 1 ether, 1000 ether);

        address actor = _getActor(actorSeed);

        stakingToken.mint(actor, amount);

        vm.startPrank(actor);
        stakingToken.approve(address(staking), amount);
        staking.stake(amount);
        vm.stopPrank();
    }

    function withdraw(uint256 amount, uint256 actorSeed) public {
        address actor = _getActor(actorSeed);

        uint256 balance = staking.balances(actor);
        if (balance == 0) return;

        amount = bound(amount, 1, balance);

        vm.prank(actor);
        staking.withdraw(amount);
    }

    function claim(uint256 actorSeed) public {
        address actor = _getActor(actorSeed);

        vm.prank(actor);
        if (staking.rewards(actor) > 0) {
            staking.claimReward();
        }
    }

    function exit(uint256 actorSeed) public {
        address actor = _getActor(actorSeed);

        vm.prank(actor);
        if (staking.balances(actor) > 0 || staking.rewards(actor) > 0) {
            staking.exit();
        }
    }

    function _getActor(uint256 seed) internal returns (address actor) {
        actor = address(uint160((seed % MAX_ACTORS) + 1));

        if (!knownActor[actor]) {
            knownActor[actor] = true;
            actors.push(actor);
        }
    }

    function sumBalances() external view returns (uint256 sum) {
        for (uint256 i = 0; i < actors.length; ) {
            sum += staking.balances(actors[i]);
            unchecked {
                ++i;
            }
        }
    }

    function getActors() external view returns (address[] memory) {
        return actors;
    }

    function actorCount() external view returns (uint256) {
        return actors.length;
    }
}
