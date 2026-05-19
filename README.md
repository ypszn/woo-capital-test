# Woo Capital Staking

## Setup

```bash
forge install foundry-rs/forge-std OpenZeppelin/openzeppelin-contracts --no-git
forge test
```

## Gas benchmark (10k users)

```bash
forge test --match-test test_GasStakeAt10kUsers -vv
```