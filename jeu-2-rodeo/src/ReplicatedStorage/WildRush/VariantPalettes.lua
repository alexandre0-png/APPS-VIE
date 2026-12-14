-- VariantPalettes : DONNEES GENEREES par tools/blender/gen_variant_palettes.py (ne pas editer a la main).
-- Sources : art/out/animaux_base/manifest_animaux_base.json et art/out/animaux_felins/manifest_animaux_felins.json
-- (palettes de blender/v5_animaux_base.py et v5_animaux_felins.py, couleurs de
-- Variants.lua). Palettes[Espece][CleVariante] = { [hexBase] = hexVariante } : seules les couleurs qui changent.
-- Lu par VariantPalette.apply (recoloration par piece des modeles approuves, voir VariantPalette.lua).
return {
	Buffalo = {
		Base = {},
		Braise = {
			["2A211B"] = "A6681A",
			["3B2B20"] = "FFA028",
			["5C4230"] = "EB7326",
			["6E5038"] = "D74623",
			["9A7A5C"] = "E9977F",
			["DCCFB4"] = "FAF6E8",
		},
		Cendre = {
			["2A211B"] = "242427",
			["3B2B20"] = "37373C",
			["5C4230"] = "58585C",
			["6E5038"] = "78787D",
			["9A7A5C"] = "AAAAB0",
		},
		Dore = {
			["2A211B"] = "A69248",
			["3B2B20"] = "FFE06E",
			["5C4230"] = "F0C84F",
			["6E5038"] = "E2B030",
			["9A7A5C"] = "EFD186",
		},
		Givre = {
			["2A211B"] = "486888",
			["3B2B20"] = "6EA0D2",
			["5C4230"] = "96C0E4",
			["6E5038"] = "BEE1F5",
			["9A7A5C"] = "DBECF3",
			["DCCFB4"] = "FAF6E8",
		},
		Nocturne = {
			["2A211B"] = "101014",
			["3B2B20"] = "18181E",
			["5C4230"] = "22222A",
			["6E5038"] = "2C2C36",
			["9A7A5C"] = "525462",
		},
		Roux = {
			["2A211B"] = "2E170D",
			["3B2B20"] = "462314",
			["5C4230"] = "733C20",
			["6E5038"] = "A0552D",
			["9A7A5C"] = "CB9F85",
		},
		Sable = {
			["2A211B"] = "624E34",
			["3B2B20"] = "967850",
			["5C4230"] = "B69B6E",
			["6E5038"] = "D7BE8C",
			["9A7A5C"] = "E9D9B9",
		},
		Soleil = {
			["2A211B"] = "A6A282",
			["3B2B20"] = "FFFAC8",
			["5C4230"] = "FFE482",
			["6E5038"] = "FFCD3C",
			["9A7A5C"] = "FFE18D",
			["DCCFB4"] = "F2C446",
		},
	},
	Cheetah = {
		Base = {},
	},
	Crocodile = {
		Albinos = {
			["356B33"] = "E1BEAF",
			["4E8A43"] = "F5EBD7",
			["D8D59C"] = "FAF2E2",
		},
		Base = {},
		Brun = {
			["356B33"] = "46321E",
			["4E8A43"] = "6E5537",
			["D8D59C"] = "AF9F8A",
		},
		Couronne = {
			["356B33"] = "F5E182",
			["4E8A43"] = "D2AA3C",
			["D8D59C"] = "E6CE8D",
		},
		Marais = {
			["356B33"] = "19322D",
			["4E8A43"] = "32554B",
			["D8D59C"] = "8E9F95",
		},
		Olive = {
			["356B33"] = "465023",
			["4E8A43"] = "6E7837",
			["D8D59C"] = "AFB28A",
		},
		Rubis = {
			["356B33"] = "6E1923",
			["4E8A43"] = "AA2D37",
			["D8D59C"] = "D0898A",
		},
		Saphir = {
			["356B33"] = "6EAAFF",
			["4E8A43"] = "2855BE",
			["D8D59C"] = "899FD4",
		},
		Toxique = {
			["356B33"] = "3C781E",
			["4E8A43"] = "78C832",
			["D8D59C"] = "B5DE88",
		},
	},
	Elephant = {
		Ancien = {
			["6E6F77"] = "EBB93C",
			["8E8F96"] = "EBE1C8",
			["E3DCCB"] = "F4ECDA",
			["F2ECDC"] = "F2C446",
		},
		Ardoise = {
			["6E6F77"] = "2D323C",
			["8E8F96"] = "555F6E",
			["E3DCCB"] = "A2A5A8",
		},
		Base = {},
		Cuivre = {
			["6E6F77"] = "784123",
			["8E8F96"] = "BE6E3C",
			["E3DCCB"] = "DBAD8D",
		},
		Foret = {
			["6E6F77"] = "325537",
			["8E8F96"] = "5F8C5F",
			["E3DCCB"] = "A7BEA0",
		},
		Glace = {
			["6E6F77"] = "78AFD7",
			["8E8F96"] = "C8EBFA",
			["E3DCCB"] = "E1F2F6",
			["F2ECDC"] = "FAF6E8",
		},
		Obsidienne = {
			["6E6F77"] = "8246C8",
			["8E8F96"] = "282630",
			["E3DCCB"] = "898586",
			["F2ECDC"] = "FAF6E8",
		},
		Rose = {
			["6E6F77"] = "BE647D",
			["8E8F96"] = "EBAAB9",
			["E3DCCB"] = "F4CED2",
		},
		Sable = {
			["6E6F77"] = "786446",
			["8E8F96"] = "B9A57D",
			["E3DCCB"] = "D8CBB1",
		},
	},
	Giraffe = {
		Base = {},
		Cacao = {
			["6A4024"] = "27170E",
			["7A5238"] = "5A3A26",
			["8A5226"] = "3C2316",
			["E2A548"] = "785037",
			["F3DDB0"] = "B59C8A",
		},
		Caramel = {
			["6A4024"] = "4E2E14",
			["7A5238"] = "A0642D",
			["8A5226"] = "78461E",
			["E2A548"] = "C8823C",
			["F3DDB0"] = "E1B88D",
		},
		Celeste = {
			["6A4024"] = "A69C68",
			["7A5238"] = "D4E6D0",
			["8A5226"] = "FFF0A0",
			["E2A548"] = "AADCFF",
			["F3DDB0"] = "D0EAF8",
		},
		Creme = {
			["6A4024"] = "7C6241",
			["7A5238"] = "D7B98A",
			["8A5226"] = "BE9664",
			["E2A548"] = "F0DCAF",
			["F3DDB0"] = "F7EACC",
		},
		Feu = {
			["6A4024"] = "7C1A10",
			["7A5238"] = "D75020",
			["8A5226"] = "BE2819",
			["E2A548"] = "F07828",
			["F3DDB0"] = "F7B282",
		},
		Lune = {
			["6A4024"] = "41487C",
			["7A5238"] = "9EA5DA",
			["8A5226"] = "646EBE",
			["E2A548"] = "D7DCF5",
			["F3DDB0"] = "E9EAF3",
		},
		Rose = {
			["6A4024"] = "75414E",
			["7A5238"] = "D291A0",
			["8A5226"] = "B46478",
			["E2A548"] = "F0BEC8",
			["F3DDB0"] = "F7D9DA",
		},
		Safran = {
			["6A4024"] = "7C3A10",
			["7A5238"] = "DA8A20",
			["8A5226"] = "BE5A19",
			["E2A548"] = "F5B928",
			["F3DDB0"] = "FAD682",
		},
	},
	Gorilla = {
		Argent = {
			["3A3A42"] = "BEBEC8",
			["55555F"] = "6E6E76",
			["A8A8B4"] = "AFADAD",
		},
		Base = {},
		Brun = {
			["3A3A42"] = "372316",
			["55555F"] = "5F412D",
			["A8A8B4"] = "A79485",
		},
		Cendre = {
			["3A3A42"] = "505055",
			["55555F"] = "969696",
			["A8A8B4"] = "C5C3BE",
		},
		Magma = {
			["3A3A42"] = "FA6E1E",
			["55555F"] = "372828",
			["A8A8B4"] = "FA6E1E",
		},
		Mousse = {
			["3A3A42"] = "284128",
			["55555F"] = "3A703A",
			["A8A8B4"] = "93AE8C",
		},
		Neon = {
			["3A3A42"] = "50F078",
			["55555F"] = "282832",
			["A8A8B4"] = "50F078",
		},
		Roux = {
			["3A3A42"] = "643216",
			["55555F"] = "AF5F2D",
			["A8A8B4"] = "D3A585",
		},
		Spectral = {
			["3A3A42"] = "FFFFFF",
			["55555F"] = "BED7EB",
			["A8A8B4"] = "FFFFFF",
		},
	},
	Hippo = {
		Base = {},
	},
	Hyena = {
		Base = {},
	},
	Leopard = {
		Base = {},
	},
	Lion = {
		Azur = {
			["8C4E1E"] = "19326E",
			["A9622A"] = "3469AC",
			["DCA44A"] = "50A0EB",
			["EBC27C"] = "9FC8ED",
		},
		Base = {},
		Blanc = {
			["8C4E1E"] = "AAA096",
			["A9622A"] = "D0C8BC",
			["DCA44A"] = "F5F0E1",
			["EBC27C"] = "FAF4E8",
		},
		Braise = {
			["8C4E1E"] = "FFC83C",
			["A9622A"] = "F58732",
			["DCA44A"] = "EB4628",
			["EBC27C"] = "F49782",
		},
		Crin = {
			["8C4E1E"] = "503219",
			["A9622A"] = "875F2A",
			["DCA44A"] = "BE8C3C",
			["EBC27C"] = "DBBE8D",
		},
		Cuivre = {
			["8C4E1E"] = "462314",
			["A9622A"] = "7D4123",
			["DCA44A"] = "B45F32",
			["EBC27C"] = "D6A588",
		},
		Noir = {
			["8C4E1E"] = "6E645F",
			["A9622A"] = "554E48",
			["DCA44A"] = "3C3732",
			["EBC27C"] = "948F88",
		},
		Ocre = {
			["8C4E1E"] = "643C23",
			["A9622A"] = "965A34",
			["DCA44A"] = "C87846",
			["EBC27C"] = "E1B292",
		},
		Soleil = {
			["8C4E1E"] = "FF961E",
			["A9622A"] = "FFC04B",
			["DCA44A"] = "FFEB78",
			["EBC27C"] = "FFF2AE",
		},
	},
	Ostrich = {
		Base = {},
	},
	Rhino = {
		Ardoise = {
			["4A4C52"] = "1D2228",
			["6A6D74"] = "2D343E",
			["8E9197"] = "505A69",
		},
		Base = {},
		Cristal = {
			["4A4C52"] = "487896",
			["6A6D74"] = "6EB9E6",
			["8E9197"] = "B9E6F5",
			["D8CDB4"] = "FAF6E8",
		},
		Lave = {
			["4A4C52"] = "A24117",
			["6A6D74"] = "FA6423",
			["8E9197"] = "463232",
			["D8CDB4"] = "FAF6E8",
		},
		Mousse = {
			["4A4C52"] = "273724",
			["6A6D74"] = "3C5537",
			["8E9197"] = "698C5F",
		},
		Rose = {
			["4A4C52"] = "784451",
			["6A6D74"] = "B9697D",
			["8E9197"] = "EBAFB9",
		},
		Rouille = {
			["4A4C52"] = "482414",
			["6A6D74"] = "6E371E",
			["8E9197"] = "AF5F37",
		},
		Terre = {
			["4A4C52"] = "3E2E20",
			["6A6D74"] = "5F4632",
			["8E9197"] = "96785A",
		},
		Titan = {
			["4A4C52"] = "9C7C2E",
			["6A6D74"] = "F0BE46",
			["8E9197"] = "D2D2E1",
			["D8CDB4"] = "F2C446",
		},
	},
	Tiger = {
		Azur = {
			["231C18"] = "19326E",
			["EC8A2E"] = "50A0EB",
		},
		Base = {},
		Blanc = {
			["231C18"] = "505F82",
			["EC8A2E"] = "F5F5F0",
		},
		Braise = {
			["231C18"] = "FFC83C",
			["EC8A2E"] = "EB4628",
		},
		Cuivre = {
			["231C18"] = "462314",
			["EC8A2E"] = "BE6432",
		},
		Dore = {
			["231C18"] = "784B1E",
			["EC8A2E"] = "EBB950",
		},
		Eclipse = {
			["231C18"] = "FFD75A",
			["EC8A2E"] = "231E3C",
		},
		Noir = {
			["231C18"] = "786E82",
			["EC8A2E"] = "2D2A30",
		},
		Sable = {
			["231C18"] = "6E5537",
			["EC8A2E"] = "D7BE8C",
		},
	},
	Zebra = {
		Aurore = {
			["26221F"] = "F05A8C",
			["3A3633"] = "9C3A5B",
			["EEEBE0"] = "FFD7BE",
		},
		Base = {},
		Brun = {
			["26221F"] = "463223",
			["3A3633"] = "2E2017",
			["EEEBE0"] = "BEA582",
		},
		Corail = {
			["26221F"] = "DC5A50",
			["3A3633"] = "8F3A34",
			["EEEBE0"] = "FAE1D7",
		},
		Electrique = {
			["26221F"] = "46E6F0",
			["3A3633"] = "2E969C",
			["EEEBE0"] = "282D3C",
		},
		Gris = {
			["26221F"] = "3C414B",
			["3A3633"] = "272A31",
			["EEEBE0"] = "B9BEC3",
		},
		Menthe = {
			["26221F"] = "288C64",
			["3A3633"] = "1A5B41",
			["EEEBE0"] = "DCF5E6",
		},
		Prisme = {
			["26221F"] = "C846E6",
			["3A3633"] = "822E96",
			["EEEBE0"] = "FAFAFF",
		},
		Royal = {
			["26221F"] = "643296",
			["3A3633"] = "412062",
			["EEEBE0"] = "EBE1F5",
		},
	},
}
