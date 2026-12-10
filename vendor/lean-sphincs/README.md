# leanSPHINCS reference EVM verifier

`LeanSphincs.sol` is copied unmodified from
[`ethereum/lean-sphincs`](https://github.com/ethereum/lean-sphincs) at commit
`164608fbb6652e77625b1d024ab85a8c738d808e` (`evm/src/LeanSphincs.sol`, SHA-256
`14f995ed9b5671a00c65781442a3e3b9907699c2b613ade9083929585a9beff0`), under its MIT OR Apache-2.0 licence.

It is kept outside `src` because it needs solc >= 0.8.24. `script/pq/deploy-pq-devnet.sh` compiles it with the
settings of the reference repository (solc 0.8.33, via IR, 1,000,000 optimizer runs, cancun) and deploys it for
`LeanSPHINCSAuthenticator`.
