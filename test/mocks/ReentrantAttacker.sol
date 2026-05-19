// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Staking} from "../../src/Staking.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {ITransferCallback} from "./ERC20WithCallback.sol";

contract ReentrantAttacker is ITransferCallback {
    Staking public staking;
    IERC20 public token;

    bool internal attacking;

    constructor(address _staking, address _token) {
        staking = Staking(_staking);
        token = IERC20(_token);
    }

    function attack(uint256 amount) external {
        token.approve(address(staking), amount);
        staking.stake(amount);
        attacking = true;
        staking.withdraw(amount);
    }

    function onTokenTransfer(address, uint256) external override {
        if (attacking) {
            attacking = false;
            staking.withdraw(1 ether);
        }
    }
}
