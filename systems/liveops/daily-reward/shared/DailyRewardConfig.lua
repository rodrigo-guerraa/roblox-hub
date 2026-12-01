-- The daily reward: one claim per UTC day, worth more each day in a row, back to day one after a
-- missed day. The amounts are neutral examples.
local DailyRewardConfig = {}

-- currency paid on day 1, 2, ... of a streak; the last one repeats for longer streaks
DailyRewardConfig.REWARDS = { 100, 150, 200, 300, 400, 500, 750 }
DailyRewardConfig.GRANT_SOURCE = "daily_reward"
-- seconds between two claim requests from one player
DailyRewardConfig.CLAIM_GAP = 0.5
-- open the window once a visit when a reward is waiting (not while onboarding runs)
DailyRewardConfig.AUTO_OPEN = true

DailyRewardConfig.WINDOW_KEY = "Daily"
DailyRewardConfig.HUD_ORDER = 1
DailyRewardConfig.REMOTE_CLAIM = "DailyClaim"
DailyRewardConfig.REMOTE_CLAIMED = "DailyClaimed"
-- what the server would pay now, for display: ready (boolean), day (number), amount (number)
DailyRewardConfig.ATTRIBUTE_READY = "DailyReady"
DailyRewardConfig.ATTRIBUTE_DAY = "DailyDay"
DailyRewardConfig.ATTRIBUTE_AMOUNT = "DailyAmount"

return DailyRewardConfig
