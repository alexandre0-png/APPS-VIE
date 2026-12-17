-- Liste des pistes pour les outils/tests Lune (le registre Roblox utilise `script`, non disponible sous Lune).
local Registry = {}
function Registry.all(): { any }
	return {
		require("../../src/ReplicatedStorage/Config/Tracks/PisteTest"),
		require("../../src/ReplicatedStorage/Config/Tracks/VerteEcureuils"),
		require("../../src/ReplicatedStorage/Config/Tracks/VertePrairie"),
		require("../../src/ReplicatedStorage/Config/Tracks/VerteSousBois"),
		require("../../src/ReplicatedStorage/Config/Tracks/VerteRetour"),
		require("../../src/ReplicatedStorage/Config/Tracks/VertePetitPas"),
		require("../../src/ReplicatedStorage/Config/Tracks/VerteVeillee"),
		require("../../src/ReplicatedStorage/Config/Tracks/BleueMeleze"),
		require("../../src/ReplicatedStorage/Config/Tracks/BleueCime"),
		require("../../src/ReplicatedStorage/Config/Tracks/BleueCombe"),
		require("../../src/ReplicatedStorage/Config/Tracks/BleueVallee"),
		require("../../src/ReplicatedStorage/Config/Tracks/RougePanorama"),
		require("../../src/ReplicatedStorage/Config/Tracks/NoireCouloir"),
		require("../../src/ReplicatedStorage/Config/Tracks/RougeChamois"),
		require("../../src/ReplicatedStorage/Config/Tracks/NoireBosses"),
		require("../../src/ReplicatedStorage/Config/Tracks/RougeLac"),
		require("../../src/ReplicatedStorage/Config/Tracks/FreerideCombe"),
		require("../../src/ReplicatedStorage/Config/Tracks/FreerideMarmottes"),
		require("../../src/ReplicatedStorage/Config/Tracks/SnowparkLePark"),
	}
end
return Registry
