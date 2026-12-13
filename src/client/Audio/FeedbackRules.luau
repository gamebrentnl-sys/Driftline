--[[
	FeedbackRules

	Pure rules for combat feedback sounds (unit tested).

	hitCues(confirms) -> { cue, ... }
	  confirms are gunplay's HitConfirmed entries:
	    { damage, shieldDamage, healthDamage, headshot, shieldBroken, killed, deployable, ... }
	  Returns at most two cues, most important first:
	    kill -> "Hit.Kill" (+ "Hit.ShieldBreak" if a shield also broke)
	    shield break -> "Hit.ShieldBreak"
	    headshot -> "Hit.Head"
	    shield only -> "Hit.Shield"
	    otherwise -> "Hit.Body"

	isLowHealth(health, maxHealth, shield, fraction) -> boolean
]]

local FeedbackRules = {}

function FeedbackRules.hitCues(confirms: { any }): { string }
	local any, head, shieldOnly, broke, killed = false, false, true, false, false
	for _, confirm in confirms do
		if type(confirm) == "table" then
			any = true
			head = head or confirm.headshot == true
			broke = broke or confirm.shieldBroken == true
			killed = killed or confirm.killed == true
			local shieldDamage = tonumber(confirm.shieldDamage) or 0
			local healthDamage = tonumber(confirm.healthDamage) or 0
			if not (shieldDamage > 0 and healthDamage == 0) then
				shieldOnly = false
			end
		end
	end
	if not any then
		return {}
	end
	if killed then
		return if broke then { "Hit.Kill", "Hit.ShieldBreak" } else { "Hit.Kill" }
	elseif broke then
		return { "Hit.ShieldBreak" }
	elseif head then
		return { "Hit.Head" }
	elseif shieldOnly then
		return { "Hit.Shield" }
	end
	return { "Hit.Body" }
end

function FeedbackRules.isLowHealth(
	health: number,
	maxHealth: number,
	shield: number,
	fraction: number
): boolean
	if health <= 0 or maxHealth <= 0 then
		return false
	end
	return shield <= 0 and health / maxHealth < fraction
end

return FeedbackRules
