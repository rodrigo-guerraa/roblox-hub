-- First-steps chain: one short objective at a time for a brand-new player. The rows below are neutral
-- examples; replace them with your game's core loop. Rules live in OnboardingChain (pure, spec'd).
local OnboardingConfig = {}

-- Roblox onboarding funnel step 1 is logged when a new player's save is first seen
OnboardingConfig.FUNNEL_JOINED = 1
OnboardingConfig.FUNNEL_JOINED_NAME = "Joined"

-- a save with any of these fields set (a positive number or a non-empty table) is a returning
-- player's: it is marked done on its first check and never sees the chain
OnboardingConfig.RETURNING_FIELDS = { "totalEarned" }

-- studs moved in one server check that count as a teleport, not walking
OnboardingConfig.MOVE_JUMP = 12
OnboardingConfig.WATCH_INTERVAL = 0.25
OnboardingConfig.SKIP_GAP = 1
OnboardingConfig.REWARD_SOURCE = "onboarding"

-- Steps, in order. Fields:
--   id, text (keyboard), touch (optional, shown with touch controls), gamepad (optional, shown while a gamepad
--   is in use; {action} names the button mapped to it, e.g. "Hold {run} to run"), goal, reward (currency), funnel
--   count     show "have/goal" on the strip (false for a one-go step)
--   events    events from OnboardingAPI.Track that count; "Move" (studs walked) and "Opened"
--             (a window opened, kind = its UIManager key) are built in
--   kinds     optional: only these kinds of the event count
--   attribute optional: a numeric Player attribute the step follows instead of events (a level)
--   tag       optional pointer: the nearest part or model with this CollectionService tag
--   folder    optional pointer: the nearest part directly inside workspace[folder]
--   tile      optional pointer: the HUD tile (UIStyle.hudButton label) that pulses
-- `funnel` numbers are reported to Roblox's onboarding funnel: add new steps with new numbers and
-- never renumber, or the dashboard mixes old and new steps.
OnboardingConfig.STEPS = {
	{
		id = "move",
		text = "Move with WASD",
		touch = "Move with the stick",
		gamepad = "Move with {move}",
		events = { "Move" },
		goal = 8,
		count = false,
		reward = 5,
		funnel = 2,
	},
	{
		id = "collect",
		text = "Collect 5 glowing orbs",
		events = { "Collect" },
		folder = "WorldPickups",
		goal = 5,
		count = true,
		reward = 10,
		funnel = 3,
	},
	{
		id = "level",
		text = "Reach level 3",
		attribute = "Level",
		goal = 3,
		count = true,
		reward = 20,
		funnel = 4,
	},
	{
		id = "codes",
		text = "Open CODES",
		events = { "Opened" },
		kinds = { "Codes" },
		tile = "Codes",
		goal = 1,
		count = false,
		reward = 25,
		funnel = 5,
	},
}

-- the strip at the top centre
OnboardingConfig.STRIP = { width = 360, phoneWidth = 300, height = 48, skipWidth = 44 }
OnboardingConfig.SKIP_ARMED = 3
OnboardingConfig.DONE_HOLD = 0.9
-- Player attributes that hide the strip and the pointer while truthy (a main menu, a death screen)
OnboardingConfig.HIDE_ATTRIBUTES = {}
OnboardingConfig.FINISH_BANNER = "ALL SET!"
OnboardingConfig.FINISH_NOTICE = ""

OnboardingConfig.ATTRIBUTE = "OnboardingJson"
OnboardingConfig.REMOTE_GUIDE = "Onboarding"
OnboardingConfig.REMOTE_STEP = "OnboardingStep"

return OnboardingConfig
