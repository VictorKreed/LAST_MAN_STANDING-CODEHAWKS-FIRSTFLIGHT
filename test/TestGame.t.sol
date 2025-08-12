pragma solidity ^0.8.20;

import {Game} from "../src/Game.sol";

contract User {
    Game public game;

    constructor(Game _game) {
        game = _game;
    }

    function claimThrone(uint256 amount) external payable {
        game.claimThrone{value: amount}();
    }

    function declareWinner() external {
        game.declareWinner();
    }

    function withdrawWinnings() external {
        game.withdrawWinnings();
    }

    receive() external payable {}
}

contract TestGame {
    Game public game;
    User[] public users;

    uint256 constant NUM_USERS = 5;

    constructor() payable {
        game = new Game(0.01 ether, 1 days, 10, 5);

        for (uint256 i = 0; i < NUM_USERS; i++) {
            User user = new User(game);
            users.push(user);
        }

        uint256 initialFunding = 100 ether;
        for (uint256 i = 0; i < NUM_USERS; i++) {
            payable(address(users[i])).transfer(initialFunding);
        }
    }

    function bound(uint256 x, uint256 min, uint256 max) internal pure returns (uint256) {
        if (x < min) return min;
        if (x > max) return max;
        return x;
    }

    function claimThroneHandler(uint8 userIndex, uint256 _amount) public {
        User user = users[userIndex % NUM_USERS];

        uint256 currentFee = game.claimFee();
        uint256 amount = bound(_amount, currentFee, currentFee + 10 ether);

        if (address(user).balance < amount) {
            payable(address(user)).transfer(amount - address(user).balance + 1 ether);
        }

        user.claimThrone(amount);
    }

    function declareWinnerHandler(uint8 userIndex) public {
        User user = users[userIndex % NUM_USERS];
        user.declareWinner();
    }

    function withdrawWinningsHandler(uint8 userIndex) public {
        User user = users[userIndex % NUM_USERS];
        user.withdrawWinnings();
    }

    function resetGameHandler() public {
        if (game.gameEnded()) {
            game.resetGame();
        }
    }

    function updateGracePeriodHandler(uint256 newGracePeriod) public {
        uint256 boundedGrace = bound(newGracePeriod, 1 hours, 7 days);
        game.updateGracePeriod(boundedGrace);
    }

    function invariant_balanceConsistency() public view {
        uint256 totalPending = 0;
        for (uint256 i = 0; i < NUM_USERS; i++) {
            totalPending += game.pendingWinnings(address(users[i]));
        }
        assert(game.getContractBalance() == game.pot() + game.platformFeesBalance() + totalPending);
    }

    function invariant_totalClaimsConsistency() public view {
        uint256 sumClaims = 0;
        for (uint256 i = 0; i < NUM_USERS; i++) {
            sumClaims += game.playerClaimCount(address(users[i]));
        }
        assert(game.totalClaims() == sumClaims);
    }

    function invariant_gameEndedRemainingTime() public view {
        if (game.gameEnded()) {
            assert(game.getRemainingTime() == 0);
        }
    }

    function testClaimThrone(uint256 _amount) public {
        uint8 userIndex = uint8(uint256(keccak256(abi.encodePacked(block.timestamp))) % NUM_USERS);
        User user = users[userIndex % NUM_USERS];

        uint256 currentFee = game.claimFee();
        uint256 amount = bound(_amount, currentFee, currentFee + 10 ether);

        if (address(user).balance < amount) {
            payable(address(user)).transfer(amount - address(user).balance + 1 ether);
        }

        uint256 prePot = game.pot();
        uint256 prePlatformBalance = game.platformFeesBalance();
        uint256 preClaimFee = game.claimFee();
        address preKing = game.currentKing();

        user.claimThrone(amount);

        uint256 platformCut = (amount * game.platformFeePercentage()) / 100;
        uint256 toPot = amount - platformCut;
        assert(game.pot() == prePot + toPot);
        assert(game.platformFeesBalance() == prePlatformBalance + platformCut);
        assert(game.claimFee() == preClaimFee + (preClaimFee * game.feeIncreasePercentage()) / 100);
        assert(game.currentKing() == address(user));
    }
}