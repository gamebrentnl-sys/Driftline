--[[
	Server entry point for hero characters: third-person hero armor
	(HeroArmor) and the cosmetic pose relay for third-person animation layers
	(PoseRelay), the weapon mirror (DLWeapon, third-person gun), plus the standard body every player gets (StandardBodyService, decision D1).
	The first two do not change gameplay, hitboxes or collisions.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HeroArmor = require(ReplicatedStorage.Shared.Characters.HeroArmor)
local GunplayServer = require(script.Parent.Gunplay.GunplayServer)
local WeaponMirror = require(script.Parent.Characters.WeaponMirror)
local StanceService = require(script.Parent.Characters.StanceService)
local PoseRelay = require(script.Parent.Characters.PoseRelay)
local StandardBodyService = require(script.Parent.Characters.StandardBodyService)

StandardBodyService.start()
PoseRelay.start()
HeroArmor.start()
WeaponMirror.start(GunplayServer.getLedger)
StanceService.start()
