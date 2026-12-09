--!strict
-- Game constants shared by client and server (ported from data/shop.json + CONTRACT-DELIVERY.md).
return {
	PeekCost = 5, -- NT$ to reveal a passed character's reading once
	TestFee = 100, -- NT$ to sit a tier test
	TestPassScore = 0.80,
	TierEligibleSeen = 2, -- a character counts once seen this many times...
	TierEligibleRatio = 0.75, -- ...and 75% of a tier's characters must qualify
	LicenseMultipliers = { [0] = 1.0, 1.2, 1.5, 1.8, 2.2 },
	StartingMoney = 300,
	DailyRent = 150,

	-- Tone colors (tones 1-4, 5 = neutral). Light = on dark panels, Dark = on light cards.
	ToneColorsLight = {
		Color3.fromHex("#ff7676"),
		Color3.fromHex("#58db84"),
		Color3.fromHex("#63aeff"),
		Color3.fromHex("#c995ff"),
		Color3.fromHex("#a3acbb"),
	},
	ToneColorsDark = {
		Color3.fromHex("#d32f2f"),
		Color3.fromHex("#2e7d32"),
		Color3.fromHex("#1565c0"),
		Color3.fromHex("#7b1fa2"),
		Color3.fromHex("#616a75"),
	},
}
