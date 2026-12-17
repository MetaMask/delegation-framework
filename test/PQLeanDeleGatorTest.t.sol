// SPDX-License-Identifier: MIT AND Apache-2.0
pragma solidity 0.8.23;

import { IVerifier } from "../src/EIP7702/pq/lean/interfaces/IVerifier.sol";
import { IPortableAccountCore } from "../src/EIP7702/pq/lean/interfaces/IPortableAccountCore.sol";
import { FrameCode } from "../src/EIP7702/pq/lean/libraries/FrameCode.sol";
import { EcdsaVerifier } from "../src/EIP7702/pq/lean/verifiers/EcdsaVerifier.sol";
import { LeanAccount4337Signers } from "../src/EIP7702/pq/lean/LeanAccount4337Signers.sol";
import { LeanAccountBase } from "../src/EIP7702/pq/lean/LeanAccountBase.sol";
import { NotSelf } from "../src/EIP7702/pq/lean/PortableAccountCore.sol";
import { PQLeanAccountInitCode } from "../src/EIP7702/pq/PQLeanAccountInitCode.sol";
import { PQLeanDeleGator } from "../src/EIP7702/pq/PQLeanDeleGator.sol";
import { PQPrecompileVerifier } from "../src/EIP7702/pq/PQPrecompileVerifier.sol";
import { LeanSphincsVerifier } from "../src/EIP7702/pq/lean/verifiers/LeanSphincsVerifier.sol";
import { LeanSphincs } from "../src/EIP7702/pq/lean-sphincs/LeanSphincs.sol";
import { ILeanSphincs } from "../src/EIP7702/pq/lean/interfaces/ILeanSphincs.sol";
import { BaseTest } from "./utils/BaseTest.t.sol";
import { Implementation, SignatureType } from "./utils/Types.t.sol";

/// @dev leanSPHINCS fixture from the wallet's lean-sphincs-wasm signer: public key, signed hash, signature of
/// hash || 0x00000000
bytes constant LS_PK = hex"799a90a83f32606432718012ef319f481b674b2f5bcf163ffa4e1ce0f774e669b20b8c52";
bytes32 constant LS_HASH = 0x01080f161d242b323940474e555c636a71787f868d949ba2a9b0b7bec5ccd3da;
bytes constant LS_SIG = hex"7e8e34fc8222ea23e832deb22ad912105dac04ca853c1a59058159f4b2e6a093fadb4000d30fd43e9b7a231a2950f740adac9942ad44b6cdc6c2ccbb7f93d72c2f934ca3c4cab636e3f4c3f5ea9f56d13a56622880bf446669fc8f08986ad260b15bb17b956195e1a80601345f0e7fb3e602517b671b7bcdb0e91e120995bde4e9ebe523208c2ca62f969cbb845122d69dd0eb336b9103a4f97da41d39a38933479864e64dd12c36871c9147daebda9412159663de929ecfb693ee5e840a136fe13db299ed3ce3d1509958ffebbea920acccc8230c6162868d977dc8213de8314e2cc8fed00876db5bcaa570dae680aabb074ace0131a4da98ab820c3abb9f4a839678aaf6019ea48824bb434ed99434a1079c2e9822be06d1647d1151a794c101a18bc547082a5ad8572a899f3c7fb0eb81ad7a71cae34bf71d7d82711e39a05d285cfc373261fd21b4d43963b3643ed1084973f3bcbcd32e9d2b0dcc81034c49374ed09b728d8ee8cc59593c55740e087c935d14059c6b689332792ddec6ffb3b694d37e1c1c81a8d1d21ad0439a845f2bf89684dbddcc2121eedc30c303fa09b12dc93c5caab53b5911557a16ef5a9ae5544def39fdfcdb76d3489f54b6aa87252bb330b7e6622fd467eb6848b81384c0c4afaa13edd4b66185a769ff206d5f452b988df7d7b97dabf4e81c4a0613193d2a3c464c747696866ac32e4ef2ea358b8f64c29df1c3394538955f12bcf64923e651f8cc414702ddae89eb2e400f96a400e864ead25a9a12d82cad03aa0ca19005d98a0bb9859ea46b4948444ff23d613f2fe7ec89f8d42778dfc8d2ade9e4e785e4358ca27aefa1f3e7e679c325583ec2066827f1ffc4fb7c6565dbd60ae85fcde56b1ccaa5975797f3bf40ec67ae9380f39bae8b4128ed66e84ba9871051b218360353d369f8da78e8519beba172e62d35eb3a65d5c3a9b8c8492827d2219aad1bdf57c3ad4f2051cde4e8527f42cb51684656474829910160bea679031df39d8363ddf806cc4d6ee88a60613fcdbd01612f280f1f7766619991cd881f8c53575777d16adee75b64c8956b50b31de16323d105250a932eec76b7aa248f5509bcb1c5dd2f7abba5c3c0d6666c5de044031860ba2cd8b141b3a7c64d71a28fd5b8c62798236815727095cb54ab17c37c0abc99bd6dadda4e0ec091e01b5144e2477a361b28597e0254988fd26d56e9f11d89a123fdd0c3dd8032fd1197ca46cb1f5918b5007b907cfd6a5919a8642a27df881b31064f41688aaf7f32d78a04d1bfca519be9332e92dde5f4c436c335235e8830a10e051e6f410718fc6e97f823d1516a155b5c730f6bbb328a366e09543c02c76e94cec98d7a45a88145cf3a303f1ef4f6a9da8df78f30f871695d7277ca8f740700c2fa9cdd8c2d7ec193d6b78514353782896f55722197fe0241be85cec8c241e722e82866778dd43874e10fc4bd2031c599dee810eb6e40b587a8cef0454c213046859ca4d7f00098ab00dd699bf6ae4fd194102094516c857646437b4c4f28f463b1669527106be4669c967a2303f2ba21041f7bbe8435ad43589238523dbf77daa1ac98f50eba2bd961f5283c751baed2ee43e2b614250e45c66a6789d8edfbb3b0b532cdebf838cc44c054f829e0d2a2ac346e7dc2e65bd7c7e00edd61c3093764b53652549fa3bd7302c43b2651950c26d22aae93dea33cbf77244e29575e7c9e33d710ee55b2c4418e1466b9f5ee93be8eb29ae964fa2e6e59c6216f47d70128644229bd9ff30443e2dfb4fa45778221096e5ea2f27675268c739f4d33f0a52b33d6c3699041d7a2341c1c8bfbde162ddc8df841640f0a8a60cc11467f8757058cef02107afe814fd756b3f9d08c2f8fb00d5e45fdae66ab9c30b44e3546475dbea64873c63d97878c08250d59a50ac2baf8f9e94ec4472c666fa0b45352468cea8a02e130a85cce51c1f64879a3ecca74a8f236729a0a878f69229d076ac97dd7977def4acac0bc22812b8575c859d6dc6718615de28237305c0f383e8d83911636761aee90a155caac3e40c545126c7622d0ecf2e3103966cb146851283bdd7bc522dfbaa43b8004a43743be74bfbd8ea61e6cdec16d024382239b5416e371b5b5c1dd9ae27998106e6c12ffd744a75673dd530e6db246068da8246f1c2e574b82c4c230eeb340b7d0a97d5e1807bf91763e6a82a525b6b31d22cbbcee7c5876f26ad8afcedc7bc9d82c275ee7e6aa0d512f1ac2dc7cb78d9a6a02e02e77675f36812ad5713de5aa6febbb72951222e5d2704e18761ca8652bd6151e42666afb9e8131375adb0ec1791ed8fa7947e85377eec8ca29f90cd8766139b0a652e0125c569e5aaaa0454c1f5ce3d79b491d403cc5fb8750106624dd4e3c909e4758dae6ffb3f78b6a43f43a025a56e5b5fc464a1db0d60579cc37b7c7ef8d40ddfe314edf25f8a355c2d5eb76ea8937ffd56b1748be79f2ea0dbd457925540a5348c6f3bf15b09de648cb509cf11538e82189b2cde1f6cf877329759e5e4ec32bc57d2bb25976b94fc8ea30ced3cd493a020940ea5228b0d03f608e95889115fee84a84a1247e93ad8d645b622f5395a7cd4a99d38aa5a98d6edd29acaa588440f7233d3436de43f81ba8b3e78530ae21f1db7b3f56f1536b92b2be053ef907800b9e52187833ee1f0122d59f7e36fbcef5ff30a867633ed92123b9dffa6f779300174f79ab5ff801dd54a0c5431c20f7efc3dd461d0313fe22d3b3916a3a487e41d6977c3e46c7c7dfc92c899db6355d820fee3ef40548b0e239d1f49dc42532db9e2104252fc69ccac19a6ae7d5b428b7810e96eef0676e76d94f2b4d0579c1f68a3e7a884cd2338eedb97e8dbad2fbd4cea6621ae6cd836918bbfd82469d5e1b1c4f96b111d1b846aca21498bad21fd9a71cb2b09aad2f2d031995f5d20242456d2526b2d3715a7c4e808fb605803aae840bb22460ea37e7b9a018a497b166261d48fba4ab8aa50d23ed0249270c44d3cd8504e1e947bf7ee70cb18626d87651d959c50d3f2b7345c4adf870bb6bfcd48c49d4ea392f3ea883e476743ca24ed57398aab8c3cb78b46a9a08766e3c8680d69164641c947093d5011213e386102980406be7e98e382696d5ec9c55bf9ef06b43033382955c33d5b30a2242f8df66d7b27b595993f0c6384ec0621cb25f816711a0636458f1a5f2967b09babd437df325f5aa9bf0859f5948c19f75ffed8c3a9724c8fa6225500fccc3b123d723f5cc3bee1550e274bec9f64c639b972b187c741c48951fb55e3262541a2fda83a81a400d8920dfcc4d32b172c21e4c31df963ae669d039d2bbfee633b925b304a73872836e319659a8b273e76d34997a19cd0a06aa91aca689a86a023ac8cffbfdb5085800e0ec077b774efc81c440485877f30730ea0299fa7d9fa2b944fd9f90bfbe9782548415654ac656d820ad5448c1bb2f2824ebfc58c2363e468b6de2d736ac9797d7c2a5830ce4b963b63adbc9a1b9d4cdc4e97c7de839060d9c289b2e1e47100e146f609ec7599b09476852f68fddd9c8284b35e5398057380fec450cfcf76df84c7909730815ccfe4b91cc3ab444b1079e0b208a6b5eba51873d1074cb581153917dd1dc0f3e37719367c1edebe4219e7e8b3dbb4626bf0ebdcb399cf04a5786cf2f29c7925cf34d4e7e11adb5aa8f32f23536cab62e8668d9deb1e3e4d42308fa4276721bba34f49876cc1b079af6af90427f75333c765b965e8222974dee675f2b836156cf0f0a47c41479506cdb605a7f087c1eb47ba64c94be1104403659b73cfde8043a637679e62bf6d4e74ed9c4c6364b5e26284370e527fb3b335b86f4babee32c98f3c8af002efb1be1e78396659a87454d7f034467da6d94b21dc588d75a83128ef2738387bec72f8b76b9704b226cb2390d875b2910a778dae4c2d3e1ae3b60002e1f1bf2bd7f396076d1c26283c6c0e4e83c774237caf7e58b0f4332bc171e7690404d8bb19267cf21e5f77c2d6c6f9313864b5fbe752777bcd3d662cac0514c7f49030c659c9502248cec0eb36bace8535f0ade0ae97a84d0e5a12584ddfe95fe9fcc4a90b07a92ebeb656586071a23503519846e4eee997725acb14bbb30b96d2b77667300f43d6c811fe7ef3a2b2a4d7f26cbca269080b84b457dec46f6f2a7bade36d29d66f128d85e77cbdbf846413d62685786e9cc45598b2fdbe454407bf142c1100fd34029b576d84dc8b38822d74c33063fdb75e085e25db45f69d658bfbc2569de76b758dc2b104f8b7fb633f6bc4b992e2b1cb887a98176aab1dfc4b1a425c06d96a582a28e45e39b85eb4237f93a554add2fc940dcb0485f33a542a590ef389a7832d23677c949b464fb52df48e5cae096b365246f6b8a4528ea4d168482ae0a08e9ee4c4a6a4b6583ccdf90e134657ec25e75ffdfc1525ef5853fe5b04c067bc34e458b3caeb7b388c6449bd2fed2d15d46edc9f22734fb810000039ce2085da8008192bc7619f46edd7eb4f68938808145a9a804d8d052fd632dd250f9b4041b2ba28326eae0d51c8d342469fe726abdc3d5cdbf9e028544b1acc4332adccf7b599181c54e2351972fca34cd5efacc8feb2207703752834e5b4bc3c340d10b3193711cac6c75b948a3e41d9fd88e61252582e68050e0404712376668f61d139b3fd3eabe93a584f2809910f9c92e05a5e1652d44e2feb66af5a6fbd8b6f19cab0be3bb1e64d661cbf50755b3c484488e5a4f510f42f9bfa66a0bc7b6f5d207151f8a3a2813b936a9675b38dbe49da6efb41efd42b9768b92492bf580c420b19b8974f37413a576e0c25edab93291b77036ae097470029d5074748306a19a60e9033b560eee902918c01db0245dbb1468cdb1323a76f4019d0ea69a5ca491c5a2abe9d8c5bc6768189e20c6567c0041bcc5389ee667db0b0426c6f1613201ef6b622eb4176d63e2004930f642c97236fb51b3718652de0414647963bd2c56079fd82404592fa189075c4885f17725dca172f0a6f236270541f690ef1b9b17c3dab69ccdf2241224a97d640156160bf003942ea825c8ea0bdbdb0b73289008a97160d5ab15704f6097e2698159aff569af9b42f61945bbcb92373e0609fa81813f6ef63efcaa0e4e772d6035865ade3f1a3c1a2a7dee487770418c3b55ddd710fdc5e1b242ddfa865b510215f5c1cea64d7947d9322e6c59262bc11531a7ebaaab0639a682c7ee6f739202d71359a67423771e8e9e9ad487ca836c9ae11f9b208d2092d23101db52140ea6486909dc832e23030e224da6ab7d4b46606401b296ec3a5e89fb5eae0910c21a6c852d8699d59f441e2892936a088d3afee108e1395cc53984745003bf1dc29bbf63ed7d8c7090d3331118fea7f9521e1b36e1bde8ed4156ead549fdd558f7b885dc6ef4fa1cf3a92d52db5ac60ad1d167d5596f9be40b631577d232a8d8909cde0fe7e6f1f3511b3a11db1baff8f4ade8ddf89d476c97cee628a8e2d528595b3e6fa7152ee2f335e3478fa68d7fa46de02de47600000162e6a606c3c1ee7f398085dd6c2bd595ae50b86cb3199cdbb08b346ff464dd3b1a80a3a7e8c3bd9160609ae97ce994a3fd8453abd67bd64c060e06036c7a9b5b1ee686d86114582ea649163523bdd1078d53aadf4145ce1ed6bb03e4ef1dddb0e4cf69cdb22981c66cb8a23b11ad69d3f2f7b0120929f733feae550a51dfc8638cfa9763ea8cd33cfdd53078720f3c9413c4b3d082b06ccba529d88ef96d2cc948d272c388115ea72f0fbc5b8bddea198d8bd7dd63cf0efb20017a4eb2c68d0d1a32dd2dfa1bcf59e53d320fd05bd9588073e75c5e8d98dd989b5cc3cf0ea8fcd0353bddb4eb2b24c9a6eb88ea4a24884a935032d976d74f77612b2c7c4f7a59f3422f1fdbb9f50c2f9ccf451d2c494f99bdd908979560c1859e2741d7e88d5905dba87c6060ab67871124ad3879b0cfb5fb12b105b2bab7bc6d5d14ac921af71a37dac1b3f9fc82d7287b0dcb40d00fa32d453b67abc52e63ab1ebe9bdf351336f29fd51cfdfa14bf43e6785aa46ab9df4ee7b8cb5b676c38740952479a644d22ccb467fbca8617730631955770e3300f33585dc180949164fb6a45b6eafc467ec1a71cdad2b0bc4d3999193da464cb15acc2e37431142a53e0e8b540b45610f7f346a7fdb17127020fb737385b20bec7403db93a759b58f857aa2c3ca930c7ebd5c16dc71c05f2b94bb9fbb7a24f31d168d46f96312800e7abf00173263eff72158c322d1b0003200abb287df0f0ed614af80c7604490458abb0930c33f0e58049e51fd53129ad1193953c861c43385e0f2a11b8b0bab6fea3a7ca39d13da9ca09450e51688a06361951475c7a0f0918c58cdac676e0e533ac979c6e2e786720d6fa1f8001667fbf1d4a258a86349b0b7015b24acac039eaf336a20e027de0d8acbb7691adc3e3f24e38ceb268a4bb2c179c03cd912635579295282c7590b9b10778492f3c65da3fd24f291bc387f85ffec886a027864cb6666c21791cc96a8ecf57834f55780c419869f6d295af53b8da3676eae737540f3cb820629436f0242ab600000690ff347982e447a64a11e961e2170b0ab1a17d4ce70a387e271ba9858475f257698e95a5eed568629fb4e48449475afd3a82bed9244c1630de97772851ebd3d08477c0d6d0c9c3c092b94593b43681c99e87719002aeb0be9da0b1ad1c682d514572de82f506e7ec0806add87ffc889a41589ea012c8f004bb4802fb4d02bc6f9a6630dbb1f3180e3fd4a8161efb744105d0384c54cc1c8545a02404660650f12f8609974445724fc4507de10529a892fd4b65e2c3ead8977a6b77af5cc1bdbffd4cf0354ef67dc18bee761184591ad424464951a2945d47bc901a5df289ab1cb5859a40bd623e86131f1328970547bd405870ad59b76af273960928b7c87d617c4d45dea7c30d3e1e42b052144dbe6ebcadccbb28cfa5ca255bbf8796b5f431911a3eb5259b406479125af74c30f20ccd9f7f27f269ff1df6584f8555ec850ab4953b0e1248c7f879ec72f1cfbe471aadac8226b60fca018acedf978fa850fe34d98d1206047f828a5765bdd72868f99f286094e98cef6e02af06cca86b263fcdf86fa62ffda28faed6f28e29e09a117b620d7201ac3914e424943bc8265eab8fb45f939d780277c810a155c43041a0ec26c290e25291f72de446c68d77e65a33b6188b6523c38e6a9d42d5215f48e2678d1629c667ad18b526bf1084bc9b2dfa9beca3c492c4b0124640504746576cb13b718de61912e1e4218ad9d2014b6a2f6089b75c8d2c2479804ffa7798691fb6f485245d2094fef999b488236b3f87b6c8af0cbbabdead8d05646368d9ec33bee48f312204f50f80c20f27c251ca0f3a1a491e990ff2c149dc48b554e1913598af610a7abc607023475f4d4101a90828fa634d51a5f39a3cf54d45407f6db2a8e6d276ffc49c496f7771b16f4c60855d508f99ee2fef1a34473fe2e17d9540aa78c1d5713d787380c7743e83e743e0c984cda9e53660b178e933b925332f49cd8740ae428f8377f2519dc0d45014ab57a8f0ff4b63c6fc51ec5ddfca0d7b3579745e68148eb0736b89dafd8176dc54921d4bc4be684bb4d39588b0c02324d83df1cd2cc8173309ee54b5b50a68a7e91e608797e1c5092f34fac1b185bb0a084ac22f38a82cb99affbb8f3b00cff1bc12d9e54f055f487d794e08e112d8340205540a9fb5c6209ebc0f8c28146ee52019f575b7120bc1a79906686eed04483b2c103924cf1607952d4345b5f99825b9d2aed53a483616e30c31d80f7694c7f69edf5bc60d220c7a455734d192d25192d5fddb5d57c735c604c6b952e8e39aa1cc66d7439e1b49c5e6de25b9bd9fac3818dfbb8ec39fd46e7cce8ff28a14f9a6c2988c872fb6ac83139079a80ffc2da05964001434ba83a1d4dc91f3bb";
address constant LEAN_SPHINCS_FRAME_VERIFIER = address(0x81a3);

/// @dev Foundry cheatcode missing from the vendored forge-std
interface IVmEvmVersion {
    function setEvmVersion(string calldata evm) external;
}

/// @dev Answers the frame instructions for MockFrameHelper and records the terminal ones
contract FrameOracle {
    bytes32 public sigHash = keccak256("sig hash");
    uint256 public scope = 3;
    uint256 public approvedScope;
    address public selfDelegate;
    mapping(bytes32 => bool) public claims;

    function setClaim(address _verifier, bytes32 _key, bytes32 _message) external {
        claims[keccak256(abi.encode(_verifier, _key, _message))] = true;
    }

    function approve(uint256 _scope) external {
        approvedScope = _scope;
    }

    function setSelfDelegate(address _delegate) external {
        selfDelegate = _delegate;
    }
}

/// @dev Stand-in for lean-account's FrameHelper without the EIP-8141 opcodes, DELEGATECALLed by the account
contract MockFrameHelper {
    FrameOracle public immutable ORACLE;

    constructor(FrameOracle _oracle) {
        ORACLE = _oracle;
    }

    fallback(bytes calldata _input) external returns (bytes memory) {
        uint8 op_ = uint8(_input[0]);
        if (op_ == 1) {
            uint256 param_ = uint256(bytes32(_input[1:33]));
            if (param_ == 0x08) return abi.encode(ORACLE.sigHash());
            if (param_ == 0x0a) return abi.encode(uint256(2));
        } else if (op_ == 2) {
            return abi.encode(ORACLE.scope());
        } else if (op_ == 3) {
            bytes32 id_ = keccak256(abi.encode(address(uint160(uint256(bytes32(_input[1:33])))), bytes32(_input[33:65]), bytes32(_input[65:97])));
            return abi.encode(ORACLE.claims(id_) ? uint256(1) : uint256(0));
        } else if (op_ == 4) {
            ORACLE.approve(uint256(bytes32(_input[1:33])));
            return "";
        } else if (op_ == 5) {
            ORACLE.setSelfDelegate(address(uint160(uint256(bytes32(_input[1:33])))));
            return "";
        }
        revert();
    }
}

/// @dev Stand-in for a callable PQ precompile: key || msg || signature is valid when signature == key || msg
contract MockPQPrecompile {
    fallback(bytes calldata _input) external returns (bytes memory) {
        bool valid_ = _input.length == 128 && keccak256(_input[:64]) == keccak256(_input[64:]);
        return abi.encode(valid_ ? uint256(1) : uint256(0));
    }
}

/**
 * @title PQ Lean DeleGator Test
 * @dev The EIP-8141 instructions are mocked through MockFrameHelper. The test EVM refuses to etch an EIP-7851 0xef0101
 * delegation, so the ECDSA-disabled delegation is only tested on a devnet.
 */
contract PQLeanDeleGatorTest is BaseTest {
    ////////////////////// Configure BaseTest //////////////////////

    constructor() {
        IMPLEMENTATION = Implementation.EIP7702Stateless;
        SIGNATURE_TYPE = SignatureType.EOA;
    }

    ////////////////////////////// State //////////////////////////////

    /// @dev Deterministic CREATE2 deployer runtime
    bytes internal constant DETERMINISTIC_DEPLOYER_CODE =
        hex"7fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffe03601600081602082378035828234f58015156039578182fd5b8082525050506014600cf3";

    address internal constant PRECOMPILE = address(0x91a3);
    address internal constant PROTOCOL_VERIFIER = address(0x81a3);
    bytes32 internal constant HASH = keccak256("message");
    bytes32 internal constant KEY = keccak256("pq public key");
    bytes32 internal constant KEY_2 = keccak256("pq public key 2");

    address internal frameHelper = makeAddr("FrameHelper");
    FrameOracle internal oracle;
    PQPrecompileVerifier internal pqVerifier;
    EcdsaVerifier internal ecdsaVerifier;
    PQLeanDeleGator internal impl;
    PQLeanDeleGator internal alice;

    ////////////////////// Set up //////////////////////

    function setUp() public override {
        super.setUp();
        IVmEvmVersion(address(vm)).setEvmVersion("osaka");

        vm.etch(PQLeanAccountInitCode.DETERMINISTIC_DEPLOYER, DETERMINISTIC_DEPLOYER_CODE);
        vm.etch(PRECOMPILE, address(new MockPQPrecompile()).code);
        vm.etch(frameHelper, FrameCode.FRAME_HELPER_RUNTIME);

        oracle = new FrameOracle();
        pqVerifier = new PQPrecompileVerifier(PRECOMPILE, PROTOCOL_VERIFIER);
        ecdsaVerifier = new EcdsaVerifier();
        impl = new PQLeanDeleGator(delegationManager, entryPoint, frameHelper);
        vm.etch(frameHelper, address(new MockFrameHelper(oracle)).code);

        vm.etch(users.alice.addr, bytes.concat(hex"ef0100", abi.encodePacked(impl)));
        alice = PQLeanDeleGator(payable(users.alice.addr));
    }

    ////////////////////// Constructor //////////////////////

    function test_constructor_revertsForWrongFrameHelper() public {
        vm.expectRevert(LeanAccountBase.FrameInstructionFailed.selector);
        new PQLeanDeleGator(delegationManager, entryPoint, address(oracle));
    }

    ////////////////////// setSigners4337 //////////////////////

    function test_setSigners4337_registersWithProofOfPossession() public {
        IPortableAccountCore.Signer[] memory signers_ = _signers(KEY);
        bytes[] memory proofs_ = _proofs(signers_);

        vm.expectEmit(true, false, false, true, address(alice));
        emit IPortableAccountCore.SignerAdded(IVerifier(address(pqVerifier)), abi.encodePacked(KEY));
        vm.prank(address(alice));
        alice.setSigners4337(signers_, proofs_);

        IPortableAccountCore.Signer[] memory stored_ = alice.signers();
        assertEq(stored_.length, 1);
        assertEq(address(stored_[0].verifier), address(pqVerifier));
        assertEq(stored_[0].key, abi.encodePacked(KEY));
        assertEq(alice.updateNonce(), 0);
        assertFalse(alice.isECDSADisabled());
    }

    function test_setSigners4337_rotationBumpsUpdateNonce() public {
        _register(KEY);
        IPortableAccountCore.Signer[] memory signers_ = _signers(KEY_2);
        bytes[] memory proofs_ = _proofs(signers_);
        vm.prank(address(alice));
        alice.setSigners4337(signers_, proofs_);
        assertEq(alice.updateNonce(), 1);
        assertEq(alice.signers()[0].key, abi.encodePacked(KEY_2));
    }

    function test_setSigners4337_revertsForWrongProof() public {
        IPortableAccountCore.Signer[] memory signers_ = _signers(KEY);
        bytes[] memory proofs_ = new bytes[](1);
        proofs_[0] = abi.encodePacked(KEY, HASH);
        vm.prank(address(alice));
        vm.expectRevert(LeanAccount4337Signers.InvalidProof.selector);
        alice.setSigners4337(signers_, proofs_);
    }

    function test_setSigners4337_revertsForMissingProof() public {
        vm.prank(address(alice));
        vm.expectRevert(LeanAccount4337Signers.InvalidProof.selector);
        alice.setSigners4337(_signers(KEY), new bytes[](0));
    }

    function test_setSigners4337_revertsForInvalidKey() public {
        IPortableAccountCore.Signer[] memory signers_ = new IPortableAccountCore.Signer[](1);
        signers_[0] = IPortableAccountCore.Signer(IVerifier(address(pqVerifier)), hex"01");
        vm.prank(address(alice));
        vm.expectRevert(abi.encodeWithSelector(IPortableAccountCore.InvalidKey.selector, address(pqVerifier), hex"01"));
        alice.setSigners4337(signers_, new bytes[](1));
    }

    function test_setSigners4337_revertsForNoSigners() public {
        vm.prank(address(alice));
        vm.expectRevert(IPortableAccountCore.NoSigners.selector);
        alice.setSigners4337(new IPortableAccountCore.Signer[](0), new bytes[](0));
    }

    function test_setSigners4337_onlySelf() public {
        IPortableAccountCore.Signer[] memory signers_ = _signers(KEY);
        bytes[] memory proofs_ = _proofs(signers_);
        vm.expectRevert(NotSelf.selector);
        alice.setSigners4337(signers_, proofs_);
    }

    function test_setSignersHash_matchesLeanAccountTypedData() public {
        IPortableAccountCore.Signer[] memory signers_ = _signers(KEY);
        bytes32 signerHash_ =
            keccak256(abi.encode(keccak256("Signer(address verifier,bytes key)"), address(pqVerifier), keccak256(abi.encodePacked(KEY))));
        bytes32 struct_ = keccak256(
            abi.encode(
                keccak256("SetSigners(Signer[] signers)Signer(address verifier,bytes key)"), keccak256(abi.encodePacked(signerHash_))
            )
        );
        bytes32 domain_ = keccak256(
            abi.encode(
                keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"),
                keccak256("LeanAccount"),
                keccak256("1"),
                block.chainid,
                address(alice)
            )
        );
        assertEq(alice.setSignersHash(signers_), keccak256(abi.encodePacked(hex"1901", domain_, struct_)));
    }

    ////////////////////// Disable ECDSA without frames //////////////////////

    function test_disableECDSA_setsFlag() public {
        _register(KEY);
        vm.expectEmit(false, false, false, false, address(alice));
        emit PQLeanDeleGator.ECDSADisabled();
        vm.prank(address(alice));
        alice.disableECDSA();

        assertTrue(alice.isECDSADisabled());
        assertEq(vm.load(address(alice), alice.PQ_STORAGE()), bytes32(uint256(1)));
        assertEq(alice.isValidSignature(HASH, signHash(users.alice, HASH)), bytes4(0xffffffff));
    }

    function test_disableECDSA_revertsWithoutSigners() public {
        vm.prank(address(alice));
        vm.expectRevert(IPortableAccountCore.NoSigners.selector);
        alice.disableECDSA();
    }

    function test_disableECDSA_onlySelf() public {
        _register(KEY);
        vm.expectRevert(NotSelf.selector);
        alice.disableECDSA();
    }

    ////////////////////// Frames //////////////////////

    function test_verifyFrame_revertsWithoutSigners() public {
        vm.prank(address(0xaa));
        vm.expectRevert(IPortableAccountCore.NoSigners.selector);
        alice.verifyFrame();
    }

    function test_verifyFrame_requiresSignerClaim() public {
        _register(KEY);
        vm.prank(address(0xaa));
        vm.expectRevert(abi.encodeWithSelector(LeanAccountBase.MissingClaim.selector, 0, PROTOCOL_VERIFIER, KEY));
        alice.verifyFrame();

        oracle.setClaim(PROTOCOL_VERIFIER, KEY, oracle.sigHash());
        vm.prank(address(0xaa));
        alice.verifyFrame();
        assertEq(oracle.approvedScope(), 3);
    }

    function test_verifyFrame_onlyFrameEntryPoint() public {
        vm.expectRevert(LeanAccountBase.NotFrameEntryPoint.selector);
        alice.verifyFrame();
    }

    function test_initialize_registersWithClaim() public {
        oracle.setClaim(PROTOCOL_VERIFIER, KEY, oracle.sigHash());
        vm.prank(address(alice));
        alice.initialize(_signers(KEY));
        assertEq(alice.signers()[0].key, abi.encodePacked(KEY));
    }

    function test_initialize_revertsWithoutClaim() public {
        vm.prank(address(alice));
        vm.expectRevert(abi.encodeWithSelector(LeanAccountBase.MissingClaim.selector, 0, PROTOCOL_VERIFIER, KEY));
        alice.initialize(_signers(KEY));
    }

    function test_setSigners_requiresCurrentAndNewClaims() public {
        _register(KEY);
        oracle.setClaim(PROTOCOL_VERIFIER, KEY_2, oracle.sigHash());
        vm.prank(address(alice));
        vm.expectRevert(abi.encodeWithSelector(LeanAccountBase.MissingClaim.selector, 0, PROTOCOL_VERIFIER, KEY));
        alice.setSigners(_signers(KEY_2));

        oracle.setClaim(PROTOCOL_VERIFIER, KEY, oracle.sigHash());
        vm.prank(address(alice));
        alice.setSigners(_signers(KEY_2));
        assertEq(alice.signers()[0].key, abi.encodePacked(KEY_2));
    }

    function test_migrate_toItselfDisablesECDSA() public {
        _register(KEY);
        vm.prank(address(alice));
        vm.expectRevert(abi.encodeWithSelector(LeanAccountBase.MissingClaim.selector, 0, PROTOCOL_VERIFIER, KEY));
        alice.migrate(address(impl), "");

        oracle.setClaim(PROTOCOL_VERIFIER, KEY, oracle.sigHash());
        vm.prank(address(alice));
        alice.migrate(address(impl), "");
        assertEq(oracle.selfDelegate(), address(impl));
    }

    function test_setSignersAndMigrate_toItselfRotatesAndDisablesECDSA() public {
        _register(KEY);
        oracle.setClaim(PROTOCOL_VERIFIER, KEY, oracle.sigHash());
        oracle.setClaim(PROTOCOL_VERIFIER, KEY_2, oracle.sigHash());
        vm.prank(address(alice));
        alice.setSignersAndMigrate(_signers(KEY_2), address(impl), "");
        assertEq(alice.signers()[0].key, abi.encodePacked(KEY_2));
        assertEq(oracle.selfDelegate(), address(impl));
    }

    function test_migrate_onlySelf() public {
        _register(KEY);
        vm.expectRevert(NotSelf.selector);
        alice.migrate(address(impl), "");
    }

    ////////////////////// isValidSignature //////////////////////

    function test_isValidSignature_acceptsECDSAWhileEnabled() public {
        assertEq(alice.isValidSignature(HASH, signHash(users.alice, HASH)), bytes4(0x1626ba7e));
    }

    function test_isValidSignature_rejectsECDSAOnceDisabled() public {
        _register(KEY);
        vm.prank(address(alice));
        alice.disableECDSA();
        assertEq(alice.isValidSignature(HASH, signHash(users.alice, HASH)), bytes4(0xffffffff));
    }

    function test_isValidSignature_acceptsMessageClaims() public {
        _register(KEY);
        assertEq(alice.isValidSignature(HASH, hex"01"), bytes4(0xffffffff));
        oracle.setClaim(PROTOCOL_VERIFIER, KEY, alice.messageHash(HASH));
        assertEq(alice.isValidSignature(HASH, hex"01"), bytes4(0x1626ba7e));
    }

    function test_isValidSignature_rejectsClaimOverTheUnwrappedHash() public {
        _register(KEY);
        oracle.setClaim(PROTOCOL_VERIFIER, KEY, HASH);
        assertEq(alice.isValidSignature(HASH, hex"01"), bytes4(0xffffffff));
    }

    function test_isValidSignature_rejectsMessageClaimsWithoutSigners() public {
        assertEq(alice.isValidSignature(HASH, hex"01"), bytes4(0xffffffff));
    }

    function test_messageHash_matchesLeanAccountTypedData() public {
        bytes32 domain_ = keccak256(
            abi.encode(
                keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"),
                keccak256("LeanAccount"),
                keccak256("1"),
                block.chainid,
                address(alice)
            )
        );
        bytes32 struct_ = keccak256(abi.encode(keccak256("AccountMessage(bytes32 hash)"), HASH));
        assertEq(alice.messageHash(HASH), keccak256(abi.encodePacked(hex"1901", domain_, struct_)));
    }

    function test_isValidSignature_acceptsLengthPrefixedSignerSignatures() public {
        _register(KEY);
        bytes memory proof_ = abi.encodePacked(KEY, alice.messageHash(HASH));
        assertEq(alice.isValidSignature(HASH, abi.encodePacked(uint16(proof_.length), proof_)), bytes4(0x1626ba7e));
        assertEq(alice.isValidSignature(HASH, abi.encodePacked(uint16(proof_.length), proof_, hex"00")), bytes4(0xffffffff));
        bytes memory wrong_ = abi.encodePacked(KEY, KEY);
        assertEq(alice.isValidSignature(HASH, abi.encodePacked(uint16(wrong_.length), wrong_)), bytes4(0xffffffff));
    }

    function test_isValidSignature_acceptsEcdsaSigner() public {
        IPortableAccountCore.Signer[] memory signers_ = new IPortableAccountCore.Signer[](1);
        signers_[0] = IPortableAccountCore.Signer(IVerifier(address(ecdsaVerifier)), abi.encodePacked(users.bob.addr));
        bytes[] memory proofs_ = new bytes[](1);
        proofs_[0] = signHash(users.bob, alice.setSignersHash(signers_));
        vm.prank(address(alice));
        alice.setSigners4337(signers_, proofs_);

        bytes memory proof_ = signHash(users.bob, alice.messageHash(HASH));
        assertEq(alice.isValidSignature(HASH, abi.encodePacked(uint16(proof_.length), proof_)), bytes4(0x1626ba7e));
    }

    ////////////////////// Init code //////////////////////

    function test_initCode_deploysAccountWithSigner() public {
        address predicted_ = PQLeanAccountInitCode.predict(address(impl), address(pqVerifier), abi.encodePacked(KEY));
        vm.expectEmit(true, false, false, true, predicted_);
        emit IPortableAccountCore.SignerAdded(IVerifier(address(pqVerifier)), abi.encodePacked(KEY));
        address account_ = _deployAccount(address(pqVerifier), abi.encodePacked(KEY));

        assertEq(account_, predicted_);
        assertEq(account_.code, abi.encodePacked(hex"363d3d373d3d3d363d73", address(impl), hex"5af43d82803e903d91602b57fd5bf3"));
        PQLeanDeleGator deployed_ = PQLeanDeleGator(payable(account_));
        IPortableAccountCore.Signer[] memory stored_ = deployed_.signers();
        assertEq(stored_.length, 1);
        assertEq(address(stored_[0].verifier), address(pqVerifier));
        assertEq(stored_[0].key, abi.encodePacked(KEY));
        assertTrue(deployed_.isECDSADisabled());

        oracle.setClaim(PROTOCOL_VERIFIER, KEY, oracle.sigHash());
        vm.prank(address(0xaa));
        deployed_.verifyFrame();
        assertEq(oracle.approvedScope(), 3);
    }

    function test_initCode_deploysAccountWithLongKey() public {
        LeanSphincsVerifier verifier_ = new LeanSphincsVerifier(ILeanSphincs(address(new LeanSphincs())), LEAN_SPHINCS_FRAME_VERIFIER);
        bytes memory key_ = LS_PK;
        address predicted_ = PQLeanAccountInitCode.predict(address(impl), address(verifier_), key_);
        vm.expectEmit(true, false, false, true, predicted_);
        emit IPortableAccountCore.SignerAdded(IVerifier(address(verifier_)), key_);
        address account_ = _deployAccount(address(verifier_), key_);

        assertEq(account_, predicted_);
        IPortableAccountCore.Signer[] memory stored_ = PQLeanDeleGator(payable(account_)).signers();
        assertEq(stored_.length, 1);
        assertEq(stored_[0].key, key_);
    }

    function test_initCode_revertsForShortKey() public {
        (bool success_,) = PQLeanAccountInitCode.DETERMINISTIC_DEPLOYER.call(
            bytes.concat(bytes32(0), PQLeanAccountInitCode.initCode(address(impl), address(pqVerifier), hex"01"))
        );
        assertFalse(success_);
    }

    ////////////////////// Verifiers //////////////////////

    function test_leanSphincsVerifier_verifiesWalletSignature() public {
        LeanSphincsVerifier verifier_ = new LeanSphincsVerifier(ILeanSphincs(address(new LeanSphincs())), LEAN_SPHINCS_FRAME_VERIFIER);
        bytes memory sig_ = LS_SIG;
        assertTrue(verifier_.isKey(LS_PK));
        assertFalse(verifier_.isKey(abi.encodePacked(KEY)));
        (address frameVerifier_, bytes32 frameKey_) = verifier_.frameClaim(LS_PK);
        assertEq(frameVerifier_, LEAN_SPHINCS_FRAME_VERIFIER);
        assertEq(frameKey_, keccak256(LS_PK));
        assertEq(verifier_.verify(LS_PK, LS_HASH, sig_), verifier_.verify.selector);
        assertEq(verifier_.verify(LS_PK, keccak256("other"), sig_), bytes4(0xffffffff));
        sig_[100] ^= 0x01;
        assertEq(verifier_.verify(LS_PK, LS_HASH, sig_), bytes4(0xffffffff));
    }

    function test_pqPrecompileVerifier() public {
        assertTrue(pqVerifier.isKey(abi.encodePacked(KEY)));
        assertFalse(pqVerifier.isKey(abi.encodePacked(bytes32(0))));
        assertFalse(pqVerifier.isKey(hex"01"));
        (address frameVerifier_, bytes32 frameKey_) = pqVerifier.frameClaim(abi.encodePacked(KEY));
        assertEq(frameVerifier_, PROTOCOL_VERIFIER);
        assertEq(frameKey_, KEY);
        assertEq(pqVerifier.verify(abi.encodePacked(KEY), HASH, abi.encodePacked(KEY, HASH)), pqVerifier.verify.selector);
        assertEq(pqVerifier.verify(abi.encodePacked(KEY), HASH, abi.encodePacked(KEY, KEY)), bytes4(0xffffffff));
        assertEq(pqVerifier.verify(hex"01", HASH, abi.encodePacked(KEY, HASH)), bytes4(0xffffffff));
    }

    function test_getVersion() public {
        assertEq(alice.PQ_VERSION(), "0.8.0");
        assertEq(alice.frameHelper(), frameHelper);
        assertEq(alice.implementation(), address(impl));
    }

    ////////////////////// Helpers //////////////////////

    function _signers(bytes32 _key) internal view returns (IPortableAccountCore.Signer[] memory signers_) {
        signers_ = new IPortableAccountCore.Signer[](1);
        signers_[0] = IPortableAccountCore.Signer(IVerifier(address(pqVerifier)), abi.encodePacked(_key));
    }

    /// @dev MockPQPrecompile proofs: key || setSignersHash
    function _proofs(IPortableAccountCore.Signer[] memory _list) internal view returns (bytes[] memory proofs_) {
        bytes32 digest_ = alice.setSignersHash(_list);
        proofs_ = new bytes[](_list.length);
        for (uint256 i; i < _list.length; ++i) {
            proofs_[i] = abi.encodePacked(_list[i].key, digest_);
        }
    }

    function _register(bytes32 _key) internal {
        IPortableAccountCore.Signer[] memory signers_ = _signers(_key);
        bytes[] memory proofs_ = _proofs(signers_);
        vm.prank(address(alice));
        alice.setSigners4337(signers_, proofs_);
    }

    function _deployAccount(address _verifier, bytes memory _key) internal returns (address deployed_) {
        (bool success_, bytes memory result_) = PQLeanAccountInitCode.DETERMINISTIC_DEPLOYER.call(
            bytes.concat(bytes32(0), PQLeanAccountInitCode.initCode(address(impl), _verifier, _key))
        );
        require(success_ && result_.length == 20, "DeployFailed");
        deployed_ = address(bytes20(result_));
    }
}
