# Canonical EIP-8130 Keystore

`Keystore.create2.hex` is the calldata for the deterministic CREATE2 deployer
(`0x4e59b44847b379578588920ca78fbf26c0b4956c`) that deploys the canonical EIP-8130 `Keystore` at
`0x813012Bd8D971928475235BBac6F0488c4A100AC`: the 32-byte salt, then the init code.

It is the `Keystore` deployment of `script/Deploy.s.sol` in [`base/eip-8130`](https://github.com/base/eip-8130) at
commit `812317be00d6829e217e0cc92f75be362fde0711` (MIT), compiled with that repository's settings (solc 0.8.36,
via IR, osaka). Its runtime code hash is
`0x9437c029a953305cb75e1f0e3fbe9fb92a4115c4b6771406e8fc9bd309113b67`, which the devnet geth expects.

`script/pq/deploy-pq-devnet.sh` deploys it when it is missing.
