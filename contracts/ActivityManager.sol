// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/**
 * @title ActivityManager
 * @notice Tracks daily check-ins and streaks for CeloPulse users.
 *         Designed for lightweight, repeatable interactions to maximize onchain activity.
 */
contract ActivityManager is Ownable, ReentrancyGuard {
    struct UserActivity {
        uint256 lastCheckIn;
        uint256 currentStreak;
        uint256 longestStreak;
        uint256 totalCheckIns;
        uint256 totalActions;
    }

    mapping(address => UserActivity) public userActivity;
    address[] public activeUsers;
    mapping(address => bool) private isRegistered;

    uint256 public totalCheckIns;
    uint256 public totalUniqueUsers;
    uint256 public constant CHECKIN_COOLDOWN = 20 hours; // Slightly less than 24h to be forgiving
    uint256 public constant STREAK_WINDOW = 48 hours;    // Grace period for streak

    // Events for Blockscout indexing
    event CheckIn(address indexed user, uint256 timestamp, uint256 streak);
    event StreakBroken(address indexed user, uint256 previousStreak);
    event NewUser(address indexed user, uint256 timestamp);
    event MilestoneReached(address indexed user, uint256 totalCheckIns, string milestone);

    constructor() Ownable(msg.sender) {}

    /**
     * @notice Daily check-in — core activity loop transaction
     * @dev Generates 1 tx per call, with streak tracking for engagement
     */
    function dailyCheckIn() external nonReentrant {
        UserActivity storage user = userActivity[msg.sender];

        // Register new user
        if (!isRegistered[msg.sender]) {
            isRegistered[msg.sender] = true;
            activeUsers.push(msg.sender);
            totalUniqueUsers++;
            emit NewUser(msg.sender, block.timestamp);
        }

        // Enforce cooldown to prevent spam but allow frequent use
        require(
            block.timestamp >= user.lastCheckIn + CHECKIN_COOLDOWN,
            "CeloPulse: Check-in cooldown active"
        );

        // Update streak
        if (user.lastCheckIn > 0 && block.timestamp <= user.lastCheckIn + STREAK_WINDOW) {
            user.currentStreak++;
        } else if (user.lastCheckIn > 0) {
            emit StreakBroken(msg.sender, user.currentStreak);
            user.currentStreak = 1;
        } else {
            user.currentStreak = 1;
        }

        // Update longest streak
        if (user.currentStreak > user.longestStreak) {
            user.longestStreak = user.currentStreak;
        }

        user.lastCheckIn = block.timestamp;
        user.totalCheckIns++;
        user.totalActions++;
        totalCheckIns++;

        emit CheckIn(msg.sender, block.timestamp, user.currentStreak);

        // Milestone events for extra engagement
        if (user.totalCheckIns == 7) {
            emit MilestoneReached(msg.sender, user.totalCheckIns, "WEEKLY_WARRIOR");
        } else if (user.totalCheckIns == 30) {
            emit MilestoneReached(msg.sender, user.totalCheckIns, "MONTHLY_MASTER");
        } else if (user.totalCheckIns == 100) {
            emit MilestoneReached(msg.sender, user.totalCheckIns, "CENTURY_CHAMPION");
        }
    }

    /**
     * @notice Record an external action (called by other contracts)
     */
    function recordAction(address user) external {
        if (!isRegistered[user]) {
            isRegistered[user] = true;
            activeUsers.push(user);
            totalUniqueUsers++;
            emit NewUser(user, block.timestamp);
        }
        userActivity[user].totalActions++;
    }

    // ─── View Functions ───

    function getUserActivity(address user) external view returns (
        uint256 lastCheckIn,
        uint256 currentStreak,
        uint256 longestStreak,
        uint256 checkIns,
        uint256 actions
    ) {
        UserActivity storage a = userActivity[user];
        return (a.lastCheckIn, a.currentStreak, a.longestStreak, a.totalCheckIns, a.totalActions);
    }

    function canCheckIn(address user) external view returns (bool) {
        return block.timestamp >= userActivity[user].lastCheckIn + CHECKIN_COOLDOWN;
    }

    function getActiveUsersCount() external view returns (uint256) {
        return activeUsers.length;
    }

    function getActiveUsers(uint256 offset, uint256 limit) external view returns (address[] memory) {
        uint256 end = offset + limit;
        if (end > activeUsers.length) end = activeUsers.length;
        uint256 length = end - offset;
        address[] memory users = new address[](length);
        for (uint256 i = 0; i < length; i++) {
            users[i] = activeUsers[offset + i];
        }
        return users;
    }
}
