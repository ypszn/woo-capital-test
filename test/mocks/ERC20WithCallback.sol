// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

interface ITransferCallback {
    function onTokenTransfer(address from, uint256 amount) external;
}

contract ERC20WithCallback is ERC20 {
    constructor(string memory name_, string memory symbol_) ERC20(name_, symbol_) {}

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }

    function transfer(address to, uint256 amount) public override returns (bool) {
        super.transfer(to, amount);
        if (to.code.length > 0) {
            ITransferCallback(to).onTokenTransfer(msg.sender, amount);
        }
        return true;
    }
}
