extends Node3D

# Grass, flowers, bushes, reeds, leaves and stones on the shared maps, for the eye
# alone: nothing here is in w.props, blocks a way, is saved or draws from the random
# numbers of the match. One share of the land is planted and repeated with the turn of
# the map, so every tribe looks at the same country. Placing runs beside the game on a
# worker. The shader sets each plant on the live ground (flora_root.gdshaderinc).
# Composed, not strewn: most of a land is grass in the tone of the ground it stands on.
# Everything else stands in GROUPS (a drift of flowers, a stand of cactus) with open
# ground between them. Far off all of it fades into the colour of the ground.
# Other things for the eye keep their place free with keep(p,r), see there.
const Maps=preload("res://net/shared_maps.gd")
const Meshes=preload("res://flora_meshes.gd")
const Variant_=preload("res://shader_variant.gd")
const CELL=.44          # metres between two places where something may grow
const CHUNK=20.         # metres of land in one drawing
const NEAR=23.          # up to here with every leaf
const SWAP=56.          # from here on only KEEP of the plants, a little bigger
const KEEP=.40
# Solid enough to throw a shadow, else they look pasted on. There are few of them.
const SOLID=["cactus","pear","snag","stones","fallen","fir"]
const SMALL=["litter","pebbles","mushroom","stones"]   # not drawn from space
# Groups. per: how many on 1000 square metres of one tribe's land. r: metres, half its
# width. long: how much longer than wide. near: what it looks for (water, wood, rock,
# road, open, any). least: never fewer. apart: metres to the next one of its kind. kinds: how many sorts, one after the other
const GROUPS={
	"great_plain":[
		{"g":"drift","per":4.6,"r":[1.8,2.7],"long":1.9,"near":"open","apart":9.,"kinds":2,"least":4},
		{"g":"rocks","per":4.,"r":[.9,1.7],"long":1.4,"near":"rock","apart":5.},
		{"g":"brush","per":3.,"r":[.9,1.6],"long":1.3,"near":"wood","apart":7.}],
	"green":[
		{"g":"drift","per":4.6,"r":[1.7,2.6],"long":1.8,"near":"open","apart":7.,"kinds":2,"least":4},
		{"g":"rocks","per":4.,"r":[.9,1.6],"long":1.4,"near":"rock","apart":5.},
		{"g":"brush","per":4.,"r":[.9,1.6],"long":1.4,"near":"wood","apart":6.}],
	"snow":[
		{"g":"thicket","per":4.4,"r":[1.5,2.7],"long":1.6,"near":"wood","apart":7.},
		{"g":"straw","per":5.,"r":[1.2,2.5],"long":1.8,"near":"open","apart":6.},
		{"g":"berry","per":2.4,"r":[.8,1.3],"long":1.5,"near":"wood","apart":9.},
		{"g":"rocks","per":4.5,"r":[1.,1.8],"long":1.4,"near":"rock","apart":5.}],
	"desert":[
		{"g":"garden","per":4.,"r":[1.2,2.1],"long":1.5,"near":"water","apart":4.},
		{"g":"cacti","per":3.2,"r":[1.2,2.0],"long":1.5,"near":"road","apart":9.},
		{"g":"rocks","per":4.5,"r":[1.,2.],"long":1.6,"near":"rock","apart":5.},
		{"g":"wisps","per":2.4,"r":[.9,1.7],"long":1.8,"near":"wood","apart":7.}],
	"volcano":[
		{"g":"burnt","per":4.5,"r":[1.2,2.2],"long":1.4,"near":"wood","apart":6.},
		{"g":"straw","per":6.,"r":[1.1,2.3],"long":1.8,"near":"any","apart":5.},
		{"g":"rocks","per":5.,"r":[1.,1.8],"long":1.4,"near":"rock","apart":5.}]}
# One line for each kind of plant, tried in this order at every place:
#   k      the mesh (flora_meshes.gd), or shrub, fir, stones, snag, fallen: models of the game
#   n      how likely it stands there, 0 to 1
#   size   metres, from and to. An adult is .56 high
#   g, of  only in groups of this name, of: only in this sort of them
#   leaf   two colours, each plant takes one between them, and  own  how much of it. The rest is the colour of the ground there
#   tip    how much lighter than the ground its upper end is
#   bloom  colours of the flowers, one for each plant
#   in     patches: which noise (0 broad, 1 and 2 smaller), where a patch begins (0 to 1), how soft its rim is
#   h      only on ground from here to there                    by   fresh, oasis, sea, wood, wild (not on open battle ground)
#   calm   how much of its height it keeps on open battle ground (.66), so armies stay in sight
# Flowers wear quiet colours, never the full blue, red, green or gold of a tribe.
const TABLE={
	"great_plain":[
		{"k":"reed","n":.55,"size":[.42,.62],"by":"fresh","leaf":["#7d8a34","#a89a45"],"own":.5,"bloom":["#5a3418"]},
		{"k":"flower","n":.96,"size":[.23,.43],"g":"drift","of":0,"calm":.85,"bloom":["#efe3c6","#e6d5b4"]},
		{"k":"spike","n":.96,"size":[.26,.52],"g":"drift","of":1,"calm":.80,"bloom":["#a48ab4","#b79cbc"]},
		{"k":"stones","n":.17,"size":[.10,.24],"g":"rocks"},
		{"k":"pebbles","n":.14,"size":[.16,.32],"g":"rocks","leaf":["#9a8c76","#c8b698"],"own":.6},
		{"k":"shrub","n":.24,"size":[.20,.36],"g":"brush","hue":["#a88a4a",.6]},
		{"k":"fallen","n":.006,"size":[.42,.62],"by":"wood"},
		{"k":"steppe","n":.97,"size":[.40,.56],"in":[0,.40,.10],"calm":.72,"tip":1.42},
		{"k":"grass","n":.80,"size":[.24,.34],"in":[1,.56,.12],"calm":.80,"tip":1.28}],
	"twin_valleys":[
		{"k":"reed","n":.62,"size":[.44,.66],"by":"fresh","leaf":["#5b8a32","#87a843"],"own":.5,"bloom":["#5a3418"]},
		{"k":"fern","n":.25,"size":[.20,.42],"by":"wood","in":[2,.52,.14],"leaf":["#4d7a2c","#6f9a40"],"own":.55,"tip":1.12},
		{"k":"mushroom","n":.020,"size":[.12,.20],"by":"wood","leaf":["#e8dcc0","#d8c8a4"],"own":1.,"bloom":["#a08460","#b89a70"]},
		{"k":"flower","n":.96,"size":[.21,.41],"g":"drift","of":0,"bloom":["#f3efe2","#ebe4cc"]},
		{"k":"flower","n":.96,"size":[.21,.41],"g":"drift","of":1,"bloom":["#d8a2b4","#e2b8c4"]},
		{"k":"stones","n":.16,"size":[.10,.24],"g":"rocks"},
		{"k":"pebbles","n":.12,"size":[.16,.30],"g":"rocks","leaf":["#8a8578","#b3ab98"],"own":.6},
		{"k":"shrub","n":.26,"size":[.20,.36],"g":"brush"},
		{"k":"fallen","n":.008,"size":[.42,.62],"by":"wood"},
		{"k":"grass","n":.88,"size":[.28,.44],"in":[0,.50,.12],"tip":1.38},
		{"k":"grass","n":.60,"size":[.20,.30],"in":[1,.60,.10],"tip":1.25}],
	"three_rivers":[
		{"k":"reed","n":.70,"size":[.48,.72],"by":"fresh","leaf":["#7a8f34","#aaa648"],"own":.5,"bloom":["#5a3418"]},
		{"k":"flower","n":.96,"size":[.21,.41],"g":"drift","of":0,"bloom":["#f0e8d0","#e6d9b8"]},
		{"k":"spike","n":.96,"size":[.26,.52],"g":"drift","of":1,"bloom":["#a392c2","#b8a6cc"]},
		{"k":"fern","n":.14,"size":[.20,.42],"by":"wood","in":[2,.52,.14],"leaf":["#6a8c2c","#94a63a"],"own":.55,"tip":1.12},
		{"k":"stones","n":.16,"size":[.10,.24],"g":"rocks"},
		{"k":"pebbles","n":.12,"size":[.16,.34],"g":"rocks","leaf":["#8d8470","#b5a68c"],"own":.6},
		{"k":"shrub","n":.24,"size":[.20,.36],"g":"brush"},
		{"k":"fallen","n":.008,"size":[.44,.64],"by":"wood"},
		{"k":"grass","n":.90,"size":[.30,.46],"in":[0,.48,.12],"tip":1.40},
		{"k":"grass","n":.60,"size":[.20,.30],"in":[1,.60,.10],"tip":1.25}],
	"the_wheel":[
		{"k":"reed","n":.66,"size":[.46,.68],"by":"fresh","leaf":["#5e8a4a","#8aa860"],"own":.5,"bloom":["#5a3a22"]},
		{"k":"fern","n":.37,"size":[.20,.42],"by":"wood","in":[2,.52,.14],"leaf":["#4a7a3c","#6a9a4e"],"own":.55,"tip":1.12},
		{"k":"mushroom","n":.030,"size":[.13,.24],"by":"wood","leaf":["#f0e6d0","#ddd0b0"],"own":1.,"bloom":["#a08460","#b89a70"]},
		{"k":"flower","n":.96,"size":[.20,.39],"g":"drift","of":0,"bloom":["#ecece6","#dfe2da"]},
		{"k":"spike","n":.96,"size":[.27,.58],"g":"drift","of":1,"bloom":["#c090b2","#cfa6c0"]},
		{"k":"stones","n":.16,"size":[.10,.24],"g":"rocks"},
		{"k":"pebbles","n":.12,"size":[.16,.30],"g":"rocks","leaf":["#7f857c","#a5ab9c"],"own":.6},
		{"k":"shrub","n":.26,"size":[.20,.36],"g":"brush"},
		{"k":"fallen","n":.008,"size":[.44,.66],"by":"wood"},
		{"k":"grass","n":.88,"size":[.28,.44],"in":[0,.50,.12],"tip":1.38},
		{"k":"grass","n":.60,"size":[.20,.30],"in":[1,.60,.10],"tip":1.25}],
	"moon_lake":[
		{"k":"reed","n":.60,"size":[.44,.64],"by":"fresh","leaf":["#8f8258","#b0a070"],"own":.9,"bloom":["#4a3524"],"snow":.25},
		{"k":"fir","n":.17,"size":[.22,.56],"g":"thicket"},
		{"k":"shrub","n":.30,"size":[.20,.36],"g":"thicket"},
		{"k":"berry","n":.34,"size":[.26,.40],"g":"berry","leaf":["#3c2a24","#54392c"],"own":1.,"bloom":["#b03024","#982820"],"snow":.2},
		{"k":"stones","n":.22,"size":[.12,.30],"g":"rocks"},
		{"k":"fallen","n":.012,"size":[.42,.62],"by":"wood"},
		{"k":"straw","n":.30,"size":[.26,.50],"g":"straw","leaf":["#75693a","#9c8c50"],"own":1.,"snow":.10},
		{"k":"straw","n":.05,"size":[.24,.38],"g":"thicket","leaf":["#75693a","#9c8c50"],"own":1.,"snow":.10}],
	"three_peaks":[
		{"k":"reed","n":.55,"size":[.42,.60],"by":"fresh","leaf":["#9c8450","#bca26a"],"own":.9,"bloom":["#4a3524"],"snow":.2},
		{"k":"fir","n":.17,"size":[.22,.56],"g":"thicket"},
		{"k":"shrub","n":.30,"size":[.20,.36],"g":"thicket"},
		{"k":"berry","n":.34,"size":[.26,.40],"g":"berry","leaf":["#3c2a24","#54392c"],"own":1.,"bloom":["#b03024","#982820"],"snow":.2},
		{"k":"stones","n":.22,"size":[.12,.30],"g":"rocks"},
		{"k":"fallen","n":.012,"size":[.42,.62],"by":"wood"},
		{"k":"straw","n":.30,"size":[.26,.50],"g":"straw","leaf":["#75693a","#9c8c50"],"own":1.,"snow":.10},
		{"k":"straw","n":.05,"size":[.24,.38],"g":"thicket","leaf":["#75693a","#9c8c50"],"own":1.,"snow":.10}],
	"white_pass":[
		{"k":"reed","n":.60,"size":[.44,.64],"by":"fresh","leaf":["#8f8258","#b0a070"],"own":.9,"bloom":["#4a3524"],"snow":.2},
		{"k":"fir","n":.17,"size":[.22,.56],"g":"thicket"},
		{"k":"shrub","n":.30,"size":[.20,.36],"g":"thicket"},
		{"k":"berry","n":.34,"size":[.26,.40],"g":"berry","leaf":["#3c2a24","#54392c"],"own":1.,"bloom":["#b03024","#982820"],"snow":.2},
		{"k":"stones","n":.22,"size":[.12,.30],"g":"rocks"},
		{"k":"fallen","n":.012,"size":[.42,.62],"by":"wood"},
		{"k":"straw","n":.30,"size":[.26,.50],"g":"straw","leaf":["#75693a","#9c8c50"],"own":1.,"snow":.10},
		{"k":"straw","n":.05,"size":[.24,.38],"g":"thicket","leaf":["#75693a","#9c8c50"],"own":1.,"snow":.10}],
	"long_caravan":[
		{"k":"reed","n":.72,"size":[.48,.72],"by":"fresh","leaf":["#5f8a2c","#92a840"],"own":.8,"bloom":["#5a3418"]},
		{"k":"canna","n":.14,"size":[.30,.44],"g":"garden","leaf":["#48702f","#64863c"],"own":.8,"bloom":["#d89a86","#e4b49a"]},
		{"k":"agave","n":.10,"size":[.24,.36],"g":"garden","leaf":["#717a50","#949666"],"own":.72},
		{"k":"grass","n":.55,"size":[.26,.42],"g":"garden","leaf":["#6c8434","#98a048"],"own":.75},
		{"k":"grass","n":.80,"size":[.24,.38],"by":"oasis","leaf":["#6c8434","#98a048"],"own":.70},
		{"k":"cactus","n":.13,"size":[.44,.80],"g":"cacti","calm":.9,"leaf":["#5f683a","#7c7e4c"],"own":.82,"bloom":["#dca0a8","#e8ceb0"]},
		{"k":"pear","n":.12,"size":[.28,.46],"g":"cacti","calm":.9,"leaf":["#696f40","#868650"],"own":.82,"bloom":["#dca0a8","#e0a888"]},
		{"k":"agave","n":.075,"size":[.24,.40],"g":"cacti","calm":.9,"leaf":["#717a50","#949666"],"own":.72},
		{"k":"thorn","n":.10,"size":[.26,.44],"g":"cacti","calm":.9,"leaf":["#6a4a2c","#8e683e"],"own":.8},
		{"k":"stones","n":.06,"size":[.10,.22],"g":"cacti"},
		{"k":"straw","n":.12,"size":[.22,.38],"g":"cacti","calm":.9,"leaf":["#a0864a","#bca466"],"own":.6},
		{"k":"stones","n":.17,"size":[.12,.32],"g":"rocks"},
		{"k":"pebbles","n":.14,"size":[.18,.38],"g":"rocks","leaf":["#8a6644","#b48e62"],"own":.5},
		{"k":"thorn","n":.12,"size":[.26,.42],"g":"rocks","leaf":["#6a4a2c","#8e683e"],"own":.8},
		{"k":"agave","n":.06,"size":[.24,.38],"g":"rocks","leaf":["#717a50","#949666"],"own":.72},
		{"k":"thorn","n":.10,"size":[.24,.40],"g":"wisps","leaf":["#6a4a2c","#8e683e"],"own":.8},
		{"k":"straw","n":.26,"size":[.26,.44],"g":"wisps","calm":.85,"leaf":["#a0864a","#bca466"],"own":.6}],
	"dry_wells":[
		{"k":"reed","n":.66,"size":[.46,.70],"by":"fresh","leaf":["#6f8a34","#9aa646"],"own":.8,"bloom":["#5a3418"]},
		{"k":"agave","n":.14,"size":[.24,.38],"g":"garden","leaf":["#7a8258","#a09f70"],"own":.70},
		{"k":"grass","n":.55,"size":[.26,.42],"g":"garden","leaf":["#7c8a3a","#a4a450"],"own":.75},
		{"k":"grass","n":.80,"size":[.24,.38],"by":"oasis","leaf":["#7c8a3a","#a4a450"],"own":.70},
		{"k":"cactus","n":.14,"size":[.44,.84],"g":"cacti","leaf":["#656c3e","#838350"],"own":.80,"bloom":["#dca0a8","#f0e4c8"]},
		{"k":"pear","n":.13,"size":[.28,.46],"g":"cacti","leaf":["#6e7444","#8c8b56"],"own":.80,"bloom":["#e0b088","#dca0a8"]},
		{"k":"agave","n":.075,"size":[.24,.40],"g":"cacti","leaf":["#7a8258","#a09f70"],"own":.70},
		{"k":"thorn","n":.10,"size":[.26,.44],"g":"cacti","leaf":["#7a5636","#a07a50"],"own":.8},
		{"k":"stones","n":.06,"size":[.10,.22],"g":"cacti"},
		{"k":"straw","n":.12,"size":[.22,.38],"g":"cacti","leaf":["#b09450","#ccb070"],"own":.6},
		{"k":"stones","n":.17,"size":[.12,.32],"g":"rocks"},
		{"k":"pebbles","n":.14,"size":[.16,.38],"g":"rocks","leaf":["#ac7f52","#d2a878"],"own":.5},
		{"k":"thorn","n":.12,"size":[.24,.42],"g":"rocks","leaf":["#7a5636","#a07a50"],"own":.8},
		{"k":"agave","n":.06,"size":[.24,.38],"g":"rocks","leaf":["#7a8258","#a09f70"],"own":.70},
		{"k":"thorn","n":.10,"size":[.24,.40],"g":"wisps","leaf":["#7a5636","#a07a50"],"own":.8},
		{"k":"straw","n":.26,"size":[.26,.44],"g":"wisps","leaf":["#b09450","#ccb070"],"own":.6}],
	"four_corners":[
		{"k":"stones","n":.17,"size":[.12,.32],"g":"rocks"},
		{"k":"straw","n":.26,"size":[.26,.44],"g":"wisps","leaf":["#b09450","#ccb070"],"own":.6}],
	"two_shores":[
		{"k":"reed","n":.55,"size":[.42,.62],"by":"fresh","leaf":["#6e8a50","#94a468"],"own":.5,"bloom":["#5a3a22"]},
		{"k":"grass","n":.62,"size":[.30,.48],"by":"sea","leaf":["#93a062","#b4b47c"],"own":.55},
		{"k":"fern","n":.26,"size":[.20,.42],"by":"wood","in":[2,.52,.14],"leaf":["#4c7a40","#6c9452"],"own":.55,"tip":1.12},
		{"k":"spike","n":.96,"size":[.18,.39],"g":"drift","of":0,"bloom":["#9c7496","#ae88a6"]},
		{"k":"flower","n":.96,"size":[.18,.37],"g":"drift","of":1,"bloom":["#e9e6de","#dcdcd2"]},
		{"k":"stones","n":.18,"size":[.10,.26],"g":"rocks"},
		{"k":"pebbles","n":.14,"size":[.16,.34],"g":"rocks","leaf":["#777d80","#9da3a2"],"own":.6},
		{"k":"shrub","n":.26,"size":[.20,.34],"g":"brush"},
		{"k":"fallen","n":.008,"size":[.42,.62],"by":"wood"},
		{"k":"grass","n":.88,"size":[.26,.42],"in":[0,.50,.12],"tip":1.38},
		{"k":"grass","n":.60,"size":[.20,.30],"in":[1,.60,.10],"tip":1.25}],
	"coral_ring":[
		{"k":"grass","n":.36,"size":[.28,.44],"by":"sea","leaf":["#93a452","#b8b86c"],"own":.55},
		{"k":"canna","n":.30,"size":[.32,.46],"by":"wood","in":[2,.62,.05],"leaf":["#2f6630","#4a803c"],"own":.6,"bloom":["#e29a80","#ecb698"]},
		{"k":"bigleaf","n":.75,"size":[.28,.44],"by":"wood","in":[1,.52,.08],"leaf":["#2f6630","#4a803c"],"own":.6},
		{"k":"flower","n":.96,"size":[.21,.43],"g":"drift","of":0,"bloom":["#e2a0b2","#ecbcc6"]},
		{"k":"flower","n":.96,"size":[.21,.43],"g":"drift","of":1,"bloom":["#f3eee0","#ebe2cc"]},
		{"k":"stones","n":.16,"size":[.10,.24],"g":"rocks"},
		{"k":"pebbles","n":.12,"size":[.14,.28],"g":"rocks","leaf":["#b7ab94","#ded2ba"],"own":.6},
		{"k":"shrub","n":.22,"size":[.20,.36],"g":"brush"},
		{"k":"fern","n":.28,"size":[.20,.42],"g":"brush","leaf":["#48883a","#6cac50"],"own":.55,"tip":1.12},
		{"k":"fallen","n":.008,"size":[.42,.62],"by":"wood"},
		{"k":"grass","n":.88,"size":[.26,.42],"in":[0,.50,.12],"tip":1.38},
		{"k":"grass","n":.60,"size":[.20,.30],"in":[1,.60,.10],"tip":1.25}],
	"trade_winds":[
		{"k":"grass","n":.38,"size":[.30,.46],"by":"sea","leaf":["#93a452","#bab66e"],"own":.55},
		{"k":"bigleaf","n":.75,"size":[.28,.46],"by":"wood","in":[1,.52,.08],"leaf":["#2f6430","#4c7e3c"],"own":.6},
		{"k":"flower","n":.96,"size":[.21,.43],"g":"drift","of":0,"bloom":["#e8b89a","#f0ceb4"]},
		{"k":"spike","n":.96,"size":[.26,.52],"g":"drift","of":1,"bloom":["#ae94c2","#c0a8cc"]},
		{"k":"stones","n":.16,"size":[.10,.24],"g":"rocks"},
		{"k":"pebbles","n":.12,"size":[.14,.28],"g":"rocks","leaf":["#a99c8a","#d0c2ae"],"own":.6},
		{"k":"shrub","n":.22,"size":[.20,.36],"g":"brush"},
		{"k":"fern","n":.28,"size":[.20,.42],"g":"brush","leaf":["#488038","#6ca44e"],"own":.55,"tip":1.12},
		{"k":"fallen","n":.008,"size":[.42,.62],"by":"wood"},
		{"k":"grass","n":.88,"size":[.26,.42],"in":[0,.50,.12],"tip":1.38},
		{"k":"grass","n":.60,"size":[.20,.30],"in":[1,.60,.10],"tip":1.25}],
	"red_river":[
		{"k":"reed","n":.62,"size":[.46,.68],"by":"fresh","leaf":["#a08034","#c49e48"],"own":.6,"bloom":["#4a2a16"]},
		{"k":"mushroom","n":.05,"size":[.14,.26],"by":"wood","leaf":["#f2e6d0","#e0d0b0"],"own":1.,"bloom":["#a84a34","#b8683a"]},
		{"k":"litter","n":.75,"size":[.34,.56],"by":"wood","petal":.65,"bloom":["#a85a2a","#b87a34","#b08a40","#8c4a2c"]},
		{"k":"flower","n":.96,"size":[.21,.43],"g":"drift","of":0,"bloom":["#b7a4cc","#c8b8d6"]},
		{"k":"flower","n":.96,"size":[.21,.43],"g":"drift","of":1,"bloom":["#efe6d2","#e4d6b8"]},
		{"k":"stones","n":.16,"size":[.10,.24],"g":"rocks"},
		{"k":"pebbles","n":.12,"size":[.16,.32],"g":"rocks","leaf":["#8a7a68","#b09c84"],"own":.6},
		{"k":"shrub","n":.26,"size":[.20,.34],"g":"brush","hue":["#9c4a2c",.65]},
		{"k":"fern","n":.19,"size":[.20,.42],"g":"brush","leaf":["#8c5a24","#b08434"],"own":.55,"tip":1.12},
		{"k":"fallen","n":.008,"size":[.44,.66],"by":"wood"},
		{"k":"steppe","n":.80,"size":[.32,.46],"in":[0,.52,.12],"tip":1.38},
		{"k":"grass","n":.55,"size":[.20,.30],"in":[1,.60,.10],"tip":1.25}],
	"fire_mountain":[
		{"k":"snag","n":.055,"size":[.45,.80],"g":"burnt"},
		{"k":"thorn","n":.26,"size":[.28,.46],"g":"burnt","leaf":["#1c1614","#3a2c26"],"own":.9},
		{"k":"fallen","n":.030,"size":[.44,.66],"g":"burnt"},
		{"k":"stones","n":.22,"size":[.10,.28],"g":"rocks"},
		{"k":"pebbles","n":.18,"size":[.18,.38],"g":"rocks","leaf":["#181616","#3a3432"],"own":.6},
		{"k":"agave","n":.10,"size":[.22,.34],"g":"rocks","leaf":["#5c3a30","#7c5444"],"own":.9},
		{"k":"straw","n":.34,"size":[.26,.46],"g":"straw","leaf":["#7a6040","#9c805a"],"own":.75}]}

# Places that belong to something else, for example the small temples and campfires of
# net/waysides.gd: nothing grows within r metres of the chart point p. Call it for every
# place (all copies, not only the one of the first tribe), best before the world raises its plants:
#   preload("res://net/shared_flora.gd").keep(p,1.6)
# Called before setup() the ground is never planted, called later the plants there draw
# back within half a second. Each world begins with an empty list. Costs nothing without a picture.
static var waiting=[]
static var live
static func keep(p:Vector2,r:float):
	if is_instance_valid(live) and live.is_inside_tree() and !live.w.is_queued_for_deletion() and !live.get_parent().get_parent().is_queued_for_deletion():
		live.free_ground.append([p,r])
		live.stamp=0
		live.next_look=.0
	else:waiting.append([p,r])

var free_ground=[]
var w
var game
var map:Dictionary
var job=-1
var plan:Array             # what the worker has laid out, one entry for each drawing
var mats=[]
var layers=[]
var stands={}              # trees near a place
var rubble={}              # stones of the map itself in each square of 2 m, only counted
var clear:Image
var clear_tex:ImageTexture
var rings:Image            # what Flatten Land cleared long ago
var rings_mark=0
var stamp=0                # what is built, as the clearing map knows it
var next_look=.0
var sprung=.0
var shown=-1
var tiers=[[],[],[]]       # drawings for close by, for the middle and for far off
var spots=[]               # [middle of a piece of land, its drawings]
var turnabout=0
var told={}                # what the paint knows already
var started=0

func setup(world):
	w=world
	map=w.match_map
	started=Time.get_ticks_msec()
	name="Flora"
	free_ground=waiting
	waiting=[]
	live=self
	process_mode=Node.PROCESS_MODE_ALWAYS
	layers=TABLE.get(map.id,[])
	if layers.is_empty() or DisplayServer.get_name()=="headless" and !OS.get_cmdline_user_args().has("flora"):return
	clear=Image.create_empty(512,256,false,Image.FORMAT_RG8)
	clear_tex=ImageTexture.create_from_image(clear)
	for o in w.props:
		if !o.small and o.kind in [w.trees,w.oak]:stands[Vector2i((o.p/1.6).floor())]=true
		elif o.kind in [w.stones,w.rocks]:
			var at=Vector2i((o.p/2.).floor())
			rubble[at]=rubble.get(at,0)+1
	var field=Field.new()
	field.samples=w._samples.duplicate()
	field.map=map
	field.pave(preload("res://net/old_roads.gd").lines(map,Maps.TURNS[map.turn]))
	field.R=w.R
	field.trees=stands
	field.rubble=rubble
	field.layers=layers
	field.gates=w.GATES.duplicate()
	field.free_ground=free_ground.duplicate()
	field.groups=GROUPS.get(map.id,GROUPS.get({"steppe":"great_plain","snow":"snow","desert":"desert","volcano":"volcano"}.get(map.look,"green")))
	for layer in layers:mats.append(paint(layer))
	if OS.get_cmdline_user_args().has("flora_at"):
		for layer in layers:print("FLORA MESH ",map.id," ",layer.k," corners ",shape(layer.k).map(func(m):return [m.surface_get_array_len(0),m.surface_get_array_index_len(0)]))
	job=WorkerThreadPool.add_task(func():plan=field.sow(),false,"flora")

func _exit_tree():
	if job>=0:WorkerThreadPool.wait_for_task_completion(job)
	job=-1
	if live==self:live=null

# ---- paint ---------------------------------------------------------------

static func tone(hex:String)->Vector3:
	var c=Color(hex).srgb_to_linear()
	return Vector3(c.r,c.g,c.b)

func paint(layer:Dictionary)->ShaderMaterial:
	var mat:ShaderMaterial
	var k:String=layer.k
	if k in ["shrub","fir"]:
		var plain=w.Groves.paint(1 if k=="fir" else 2,w.Groves.FIR if k=="fir" else w.Groves.SHRUB)
		mat=plain
		mat.shader=Variant_.pick("res://canopy.gdshader",["ROOTED"])
		mat.set_shader_parameter("perch",.92 if k=="fir" else .40)
		mat.set_shader_parameter("turning",minf(.0,map.country.get("turning",.0)))
		mat.set_shader_parameter("laden",.15 if k=="fir" else 1.)
		if layer.has("hue"):
			var c=tone(layer.hue[0])
			mat.set_shader_parameter("hue",Vector4(c.x,c.y,c.z,layer.hue[1])*Vector4(5.,5.,5.,1.))
	else:
		mat=ShaderMaterial.new()
		mat.shader=preload("res://flora.gdshader")
		var petals=PackedVector3Array()
		for c in layer.get("bloom",[]):petals.append(tone(c)*.80)
		mat.set_shader_parameter("bloom_count",petals.size())
		petals.resize(6)
		mat.set_shader_parameter("blooms",petals)
		var leaves=layer.get("leaf",["#808080","#808080"])
		mat.set_shader_parameter("leaf_a",tone(leaves[0]))
		mat.set_shader_parameter("leaf_b",tone(leaves[1]))
		mat.set_shader_parameter("own",layer.get("own",.0))
		mat.set_shader_parameter("bloom_own",layer.get("petal",.90))
		mat.set_shader_parameter("tip",layer.get("tip",1.3))
		mat.set_shader_parameter("span",.85 if k in ["grass","steppe","reed","flower","spike","plume","straw","fern"] else .30)
		mat.set_shader_parameter("foot",.60 if k=="fern" else .82)
		mat.set_shader_parameter("foot_own",layer.get("own",.0) if k=="straw" or map.country.season[1]>.5 and k=="reed" else .0)
		mat.set_shader_parameter("spare",.30 if k=="fern" else (.18 if k=="straw" else .0))
		mat.set_shader_parameter("bloom_share",.22 if k in ["cactus","pear"] else 1.)
		mat.set_shader_parameter("glow",layer.get("glow",.0))
		mat.set_shader_parameter("snow_hold",layer.get("snow",.8))
		mat.set_shader_parameter("sway",{"litter":.0,"berry":.15,"pebbles":.0,"stones":.0,"snag":.0,"fallen":.0,"cactus":.0,"pear":.0,"agave":.12,"mushroom":.0,"thorn":.15,"bigleaf":.55,"canna":.5,"fern":.7}.get(k,1.))
		mat.set_shader_parameter("flat_light",{"cactus":.2,"berry":.3,"pear":.25,"pebbles":.15,"mushroom":.35,"stones":.0,"snag":.0,"fallen":.0,"agave":.4,"bigleaf":.45,"canna":.45,"fern":.70}.get(k,.80))
		mat.set_shader_parameter("shine",.25 if k in ["stones","snag","fallen","pebbles","cactus","pear","thorn","berry"] else 1.)
		mat.set_shader_parameter("mottle",1. if k=="litter" else .0)
		if k in ["stones","snag","fallen"]:
			mat.set_shader_parameter("painted",true)
			mat.set_shader_parameter("grey",k=="stones")
			if k=="stones":mat.set_shader_parameter("peak_stone",preload("res://net/shared_maps.gd").peak_stone(map))
			mat.set_shader_parameter("skin",w.plant_mats[(w.stones if k=="stones" else w.oak).resource_path].get_shader_parameter("map"))
	mat.set_shader_parameter("keep",KEEP)
	mat.set_shader_parameter("swap",SWAP)
	mat.set_shader_parameter("field",w.tex)
	mat.set_shader_parameter("clear_map",clear_tex)
	mat.set_shader_parameter("sprung",.0)
	mat.set_shader_parameter("turf",k in ["grass","steppe"])
	if layer.get("by","")=="fresh":mat.set_shader_parameter("waterline",Vector2(-.30,-.12))
	elif layer.get("by","")=="sea":mat.set_shader_parameter("waterline",Vector2(.20,.34))
	elif k in ["stones","pebbles"]:mat.set_shader_parameter("waterline",Vector2(.12,.24))
	return mat

# Near and far mesh of a kind.
static var shapes={}
func shape(k:String)->Array:
	if shapes.has(k):return shapes[k]
	var out
	match k:
		"shrub":out=[w.Groves.SHRUB,airy(w.Groves.SHRUB,2,1.35)]
		"fir":out=[w.Groves.FIR,airy(w.Groves.FIR,3,1.55)]
		"stones":
			var item=w.stones.instantiate()
			out=[item.get_child(0).mesh,item.get_child(0).mesh]
			item.free()
		"snag","fallen":out=[bare_wood(),bare_wood()]
		_:out=Meshes.pair(k)
	shapes[k]=out
	return out

# The same bush for far off: the wood and one leaf in so many, each a little wider.
func airy(mesh:Mesh,one_in:int,wider:float)->ArrayMesh:
	var a=mesh.surface_get_arrays(0)
	var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var parts:PackedByteArray=a[Mesh.ARRAY_CUSTOM0]
	var from:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var owner_=PackedInt32Array(range(v.size()))
	for i in range(0,from.size(),3):
		var low=mini(root_of(owner_,from[i]),mini(root_of(owner_,from[i+1]),root_of(owner_,from[i+2])))
		for j in 3:owner_[root_of(owner_,from[i+j])]=low
	var leaves={}
	for i in v.size():
		if parts[i*4+1]<=40:continue
		var r=root_of(owner_,i)
		if !leaves.has(r):leaves[r]=[]
		leaves[r].append(i)
	var kept={}
	var number=0
	for r in leaves:
		number+=1
		if number%one_in:continue
		kept[r]=true
		var middle=Vector3.ZERO
		for i in leaves[r]:middle+=v[i]/leaves[r].size()
		for i in leaves[r]:v[i]=middle+(v[i]-middle)*wider
	var ix=PackedInt32Array()
	for i in range(0,from.size(),3):
		if parts[from[i]*4+1]>40 and !kept.has(root_of(owner_,from[i])):continue
		for j in 3:ix.append(from[i+j])
	a[Mesh.ARRAY_VERTEX]=v
	a[Mesh.ARRAY_INDEX]=ix
	var out=ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,[],{},mesh.surface_get_format(0)&~((1<<Mesh.ARRAY_FORMAT_CUSTOM_BASE)-1))
	return out

static func root_of(owner_:PackedInt32Array,i:int)->int:
	while owner_[i]!=i:i=owner_[i]
	return i

# The trunk and boughs of the big tree without a leaf.
static var wood_:ArrayMesh
func bare_wood()->ArrayMesh:
	if wood_:return wood_
	var a=w.Groves.OAK.surface_get_arrays(0)
	var parts:PackedByteArray=a[Mesh.ARRAY_CUSTOM0]
	var from:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var known={}
	var slots=[]
	slots.resize(Mesh.ARRAY_MAX)
	var v=PackedVector3Array()
	var n=PackedVector3Array()
	var u=PackedVector2Array()
	var ix=PackedInt32Array()
	for i in range(0,from.size(),3):
		if parts[from[i]*4+1]>40:continue
		for j in 3:
			var at=from[i+j]
			if !known.has(at):
				known[at]=v.size()
				v.append(a[Mesh.ARRAY_VERTEX][at])
				n.append(a[Mesh.ARRAY_NORMAL][at])
				u.append(a[Mesh.ARRAY_TEX_UV][at])
			ix.append(known[at])
	slots[Mesh.ARRAY_VERTEX]=v
	slots[Mesh.ARRAY_NORMAL]=n
	slots[Mesh.ARRAY_TEX_UV]=u
	slots[Mesh.ARRAY_INDEX]=ix
	wood_=ArrayMesh.new()
	wood_.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,slots)
	return wood_

# ---- every frame ---------------------------------------------------------

# Called where the wind is set (globe.gd wind_frame), only when there is a picture.
func sync(g):
	game=g
	if mats.is_empty():return
	if job>=0:
		if !WorkerThreadPool.is_task_completed(job):return
		WorkerThreadPool.wait_for_task_completion(job)
		job=-1
		for item in plan:raise(item)
		print("FLORA ",map.id," ",plan.reduce(func(sum,p):return sum+p.all.size()/20,0)," plants in ",plan.size()," groups after ",Time.get_ticks_msec()-started," ms")
		if OS.get_cmdline_user_args().has("flora_at"):
			for i in layers.size():
				for p in plan:
					if p.layer==i and p.all.size()>60:
						print("FLORA AT ",map.id," ",layers[i].k," ",snappedf(p.all[16],.1),",",snappedf(p.all[17],.1))
						break
		plan=[]
	var kind:int=g.settings.MEADOWS.find(g.settings.meadow)
	var low:bool=g.settings.video.quality=="Low"
	var want=0 if kind==0 or g.front else (1 if kind==1 or low else 2)
	if want!=shown:
		shown=want
		visible=want>0
		for n in tiers[2]:n.visibility_range_begin=SWAP if want>1 else .0
		turnabout=0
	if want==0:return
	# What lies behind the horizon is not even handed to the card.
	turnabout-=1
	if turnabout<0:
		turnabout=5
		var lens=get_viewport().get_camera_3d()
		if lens:
			var eye:Vector3=lens.global_position
			var rim=w.R*w.R-eye.length()*16.
			for s in spots:
				var there:bool=eye.dot(s[0])>rim
				for n in s[1]:n.visible=there and (want>1 or n in s[2])
	var now:float=Time.get_ticks_msec()*.001
	if now>=next_look:
		# A ring of Flatten Land that goes bare just now is followed more closely.
		next_look=now+(.3 if w.clearings.is_empty() or w.phase-w.clearings[-1][2]>1.2 else .05)
		tidy()
	sprung=minf(1.,sprung+.02)
	var sea:ShaderMaterial=w.sea_mat
	var values={"climate":g.climate.state,"sprung":smoothstep(.0,1.,sprung)}
	for key in ["turf_sun","lay_map","aftermath_map","aftermath_live","aftermath_fade","trample"]:
		var x=sea.get_shader_parameter(key)
		if x!=null:values[key]=x
	for key in values:
		if is_same(told.get(key),values[key]) or told.get(key)==values[key]:continue
		told[key]=values[key]
		for mat in mats:mat.set_shader_parameter(key,values[key])

func raise(item:Dictionary):
	var pair=shape(layers[item.layer].k)
	var tiny:bool=layers[item.layer].k in SMALL
	var own=[]
	for tier in 3:
		var buffer:PackedFloat32Array=item.kept if tier==2 else item.all
		if buffer.is_empty() or tier==1 and pair[0]==pair[1]:continue
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_colors=true
		mm.use_custom_data=true
		mm.mesh=pair[0 if tier==0 else 1]
		mm.instance_count=buffer.size()/20
		mm.buffer=buffer
		var node=MultiMeshInstance3D.new()
		node.multimesh=mm
		node.material_override=mats[item.layer]
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if tier<2 and layers[item.layer].k in SOLID else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb=item.box
		node.visibility_range_begin=[.0,NEAR,SWAP][tier]
		node.visibility_range_end=[NEAR if pair[0]!=pair[1] else SWAP,SWAP,SWAP+26. if tiny else .0][tier]
		tiers[tier].append(node)
		own.append(node)
		add_child(node)
	spots.append([item.box.get_center().normalized()*w.R,own,own.slice(-1) if !item.kept.is_empty() else []])

# Bare ground where people live: houses, towers, gates, what is being built, worn
# ways and roads. Drawn again only when something was built or fell.
func tidy():
	var roads=w.sea_mat.get_shader_parameter("old_road")
	var mark=hash([w.occupied,roads,w.clearings,w.clearings.map(bareness)])
	if mark==stamp:return
	stamp=mark
	# Rings that are healed do not change any more and are drawn once.
	var healed=w.clearings.filter(func(c):return bareness(c)<=.5 and w.phase-c[2]>1.)
	if !rings or hash(healed)!=rings_mark:
		rings_mark=hash(healed)
		rings=Image.create_empty(512,256,false,Image.FORMAT_RG8)
		for c in healed:ring(rings,c[0],c[1],.5)
	clear.copy_from(rings)
	for o in w.occupied:
		var gate:bool=o[0] in w.GATES
		dot(o[0],o[0],o[1]+(.95 if gate else .30))
		for home in w.homes:
			if !gate and o[0].distance_to(home)<13.:dot(o[0],home+Vector2(2.,1.15),.42)
	for home in w.homes:dot(home,home,2.3)
	for spot in free_ground:dot(spot[0],spot[0],maxf(.0,spot[1]-.2))
	if roads is PackedVector4Array:
		for r in roads:
			if r!=Vector4.ZERO:dot(Vector2(r.x,r.y),Vector2(r.z,r.w),1.25)
	for c in w.clearings:
		if c not in healed:ring(clear,c[0],c[1],bareness(c))
	clear_tex.update(clear)

# How bare a ring of Flatten Land is: all at once, then the grass comes back while the
# pressed earth fades (terrace_look.gd). Flowers, bushes and stones stay away.
func bareness(c:Array)->float:
	var age:float=w.phase-c[2]
	if age<.9:return snappedf(smoothstep(.0,.9,age),.05)
	return snappedf(lerpf(1.,.5,smoothstep(14.,42.,age)),.05)

func ring(on:Image,p:Vector2,r:float,v:float):
	var lo=Vector2i(((p-Vector2.ONE*(r+1.))*2.).floor())
	var hi=Vector2i(((p+Vector2.ONE*(r+1.))*2.).ceil())
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			if x< -256 or x>255 or y< -128 or y>127:continue
			var d=Vector2(x,y)*.5-p
			# Not a perfect circle: the rim wanders a little.
			var a=d.angle()
			var rim=r-.15+.22*sin(a*3.+p.x)+.16*sin(a*7.+p.y)
			var k=v*clampf((rim+.3-d.length())/.6,.0,1.)
			var was=on.get_pixel(x+256,y+128)
			if k>was.g:on.set_pixel(x+256,y+128,Color(was.r,k,.0))

# A round spot, or a way from a to b.
func dot(a:Vector2,b:Vector2,r:float):
	var lo=Vector2i(((a.min(b)-Vector2.ONE*(r+.5))*2.).floor())
	var hi=Vector2i(((a.max(b)+Vector2.ONE*(r+.5))*2.).ceil())
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			if x< -256 or x>255 or y< -128 or y>127:continue
			var q=Vector2(x,y)*.5
			var v=clampf((r+.45-q.distance_to(Geometry2D.get_closest_point_to_segment(q,a,b)))/.6,.0,1.)
			var was=clear.get_pixel(x+256,y+128)
			if v>was.r:clear.set_pixel(x+256,y+128,Color(v,was.g,.0))

# ---- where it grows, on a worker ------------------------------------------

class Field extends RefCounted:
	var samples:PackedFloat32Array
	var map:Dictionary
	var R:float
	var trees:Dictionary
	var rubble:Dictionary
	var layers:Array
	var groups:Array
	var gates:Array
	var free_ground:Array
	var rng=RandomNumberGenerator.new()
	var bins={}
	var beds={}              # groups that reach a square of BED metres
	var ways:Array
	var home:Vector2
	var broad=FastNoiseLite.new()
	var smaller=FastNoiseLite.new()
	var ragged=FastNoiseLite.new()
	var tally={}
	var land=0
	var paved={}             # squares of half a metre under an old road
	const BED=5.

	func pave(lines:Array):
		for line in lines:
			var reach:float=line[0]+.3
			for i in range(1,line[1].size()):
				var a:Vector2=line[1][i-1]
				var b:Vector2=line[1][i]
				for k in ceili(a.distance_to(b)/.4)+1:
					var c=a.move_toward(b,k*.4)
					var wide=reach/maxf(.3,cos(c.y/R))
					for y in range(floori((c.y-reach)*2.),floori((c.y+reach)*2.)+1):
						for x in range(floori((c.x-wide)*2.),floori((c.x+wide)*2.)+1):paved[Vector2i(x,y)]=true

	func height(p:Vector2)->float:
		var a=p*2.
		var x=floori(a.x)
		var y=floori(a.y)
		var f=a-Vector2(x,y)
		var left=(x+256)&511
		var right=(x+257)&511
		var top=clampi(y+128,0,255)*512
		var low=clampi(y+129,0,255)*512
		return lerpf(lerpf(samples[top+left],samples[top+right],f.x),lerpf(samples[low+left],samples[low+right],f.x),f.y)

	# Metres from the nearest lake or river of the drawing, 9 when there is none.
	func fresh(q:Vector2)->float:
		var best=9.
		for row in map.lake:
			var axes=Vector2(row[2],row[3])
			best=minf(best,(((q-Vector2(row[0],row[1]))/axes).length()-1.)*minf(axes.x,axes.y))
		for row in map.river:best=minf(best,along(q,row)-row[4])
		return best

	func along(q:Vector2,row:Array)->float:
		var a=Vector2(row[0],row[1])
		var b=Vector2(row[2],row[3])
		var axis=a.direction_to(b)
		var t=clampf((q-a).dot(axis)/a.distance_to(b),.0,1.)
		return q.distance_to(a.lerp(b,t)+axis.orthogonal()*row[5]*sin(PI*t))

	# Metres from the way people take: the painted road, or else the ways of the drawing.
	func road(q:Vector2)->float:
		var best=99.
		var trails:Array=map.get("trails",[])
		for trail in trails: # half a width, then the points
			for i in range(2,trail.size()):
				best=minf(best,q.distance_to(Geometry2D.get_closest_point_to_segment(q,Vector2(trail[i-1][0],trail[i-1][1]),Vector2(trail[i][0],trail[i][1])))-trail[0])
		if trails.is_empty():
			for row in map.road:best=minf(best,along(q,row))
		return best

	func patch(rule:Array,values:Array)->float:
		return smoothstep(rule[1]-rule[2],rule[1]+rule[2],values[rule[0]])

	func shady(p:Vector2,reach:int)->float:
		var cell=Vector2i((p/1.6).floor())
		var sum=.0
		for y in range(-reach,reach+1):
			for x in range(-reach,reach+1):
				if trees.has(cell+Vector2i(x,y)):sum+=1.
		return sum

	# How many stones the map has within about 4 metres.
	func stony(p:Vector2)->float:
		var cell=Vector2i((p/2.).floor())
		var sum=.0
		for y in range(-2,3):
			for x in range(-2,3):sum+=rubble.get(cell+Vector2i(x,y),0)
		return sum

	# ---- groups

	# Every group looks at many places and takes the one that suits it best.
	func gather():
		var acres=0
		for y in range(-28,29):
			for x in range(-int(map.shore*.5),int(map.shore*.5)+1):
				var p=Vector2(x,y)*2.
				if height(p)>.35 and Maps.fold(map,p)[2]==0:acres+=1
		for row in groups:
			var own=[]
			var number=0
			for i in maxi(row.get("least",1),roundi(row.per*acres*.004)):
				var best=-INF
				var place:Vector2
				var r=rng.randf_range(row.r[0],row.r[1])
				for t in 260:
					var p=Vector2(rng.randf_range(-map.shore,map.shore),rng.randf_range(-56.,56.))
					var h=height(p)
					if h<.40 or h>1.9:continue
					var there=Maps.fold(map,p)
					if there[2]!=0 or there[1]<r*.8:continue
					var q:Vector2=there[0]
					if q.distance_to(home)<r+7.:continue
					if gates.any(func(g):return p.distance_to(g)<r+5.2):continue
					if own.any(func(o):return o.distance_to(q)<row.apart):continue
					var score=worth(row,p,q,h,r)+rng.randf()*.8
					if score>best:
						best=score
						place=q
				if best<-1.5:continue
				own.append(place)
				var axis=Vector2.from_angle(rng.randf()*TAU)
				var sort=number%int(row.get("kinds",1))
				number+=1
				bed(row.g,sort,place,r,axis,row.long)
				# Smaller ones come loose from a big one.
				for k in rng.randi_range(1,3):
					var away=axis.rotated(rng.randfn()*.6)*(1. if rng.randf()<.5 else -1.)
					bed(row.g,sort,place+away*r*row.long*rng.randf_range(1.05,1.5),r*rng.randf_range(.22,.45),axis,1.3)

	func worth(row:Dictionary,p:Vector2,q:Vector2,h:float,r:float)->float:
		var water=fresh(q)
		if water<r*.6:return -9.
		var open=Maps.open_ground(map,q)
		var way=road(q)
		var out=.0
		if row.near!="road" and way<r*.8+.6:out-=1.2
		if row.g=="rocks":out-=.18*maxf(.0,stony(p)-5.)
		elif row.g in ["thicket","berry"]:out-=.12*maxf(.0,stony(p)-12.)
		match row.near:
			"water":out-=absf(water-r-.4)*.8
			"wood":out+=minf(1.6,shady(p,1)*.5)-1.-open*.8
			"rock":
				var foot=.0
				for k in 8:foot=maxf(foot,height(p+Vector2.from_angle(k*TAU/8.)*(r+1.3))-h)
				out+=minf(1.5,foot*1.2)-1.-open*.5
			"road":out-=absf(way-r-1.8)*.6+(3. if way<r+.8 else .0)
			"open":out-=minf(1.5,shady(p,1)*.5)
		return out

	func bed(g:String,sort:int,c:Vector2,r:float,axis:Vector2,long:float):
		var item=[g,sort,c,r,axis,long]
		var far=r*long*1.4
		for y in range(floori((c.y-far)/BED),floori((c.y+far)/BED)+1):
			for x in range(floori((c.x-far)/BED),floori((c.x+far)/BED)+1):
				var key=Vector2i(x,y)
				if !beds.has(key):beds[key]=[]
				beds[key].append(item)

	# How deep a place lies in each group: 1 in the heart, 0 outside. The rim is ragged.
	func groups_at(q:Vector2)->Dictionary:
		var out={}
		for item in beds.get(Vector2i((q/BED).floor()),[]):
			var d:Vector2=q-item[2]
			var e=Vector2(d.dot(item[4])/item[5],d.cross(item[4])).length()/item[3]+.42*ragged.get_noise_2dv(q)
			var v=1.-smoothstep(.28 if item[0] in ["drift","straw"] else .55,1.05,e)   # drifts thin out to the rim
			if v<=.0:continue
			for key in [item[0],item[0]+str(item[1])]:out[key]=maxf(v,out.get(key,.0))
		return out

	# ---- the colour of the ground, as ground_look.gdshaderinc paints it in broad strokes

	var maps_=[]
	func look(which:int,uv:Vector2)->Color:
		var img:Image=maps_[which]
		return img.get_pixel(posmod(floori(uv.x*img.get_width()),img.get_width()),posmod(floori(uv.y*img.get_height()),img.get_height()))

	func ready_maps():
		for item in [["res://atmo_currents.res",128],["res://detail_grassland.res",256],["res://atmo_grain.res",0]]:
			var img:Image=load(item[0]).duplicate()
			if img.is_compressed():img.decompress()
			img.clear_mipmaps()
			if item[1]>0:img.resize(item[1],item[1],Image.INTERPOLATE_LANCZOS)
			maps_.append(img)

	func soil(c:Vector2,h:float,up:Vector3,grade:float)->Vector3:
		var dress:Array=map.country.dress
		var season:Array=map.country.season
		if season[1]>.5:return Vector3(.445,.505,.60)
		var a=Vector2(c.dot(Vector2(.787,.617)),c.dot(Vector2(-.617,.787)))+h*Vector2(.125,-.29)
		var bed=look(0,a*Vector2(.047,.037))
		var row=look(0,(a+Vector2(bed.r-.5,bed.g-.5)*.235)*Vector2(.163,.237))
		var far:Color
		if dress!=[.0,.0,.0,.0]:far=look(1,a*.031+.03*Vector2(bed.g-.5,bed.r-.5))
		var out:Vector3
		if dress[0]>.0:
			var dune=.5+.5*sin(c.dot(Vector2(.31,.52))+4.2*bed.b+2.1*far.a)
			out=Vector3(.375,.232,.112).lerp(Vector3(.640,.452,.245),clampf(.42*dune+.17+.30*far.b,.0,1.))
			out=out.lerp(Vector3(.70,.545,.335),smoothstep(.62,.95,dune)*.45)
			out=out.lerp(out*Vector3(1.02,.74,.56),.62*smoothstep(.44,.66,.6*bed.a+.4*far.g))
			return out*.92
		if dress[1]>.0:
			out=Vector3(.030,.030,.035).lerp(Vector3(.115,.115,.124),.60*smoothstep(.44,.66,.6*far.b+.4*bed.r))
			return out.lerp(Vector3(.085,.036,.026),smoothstep(.60,.80,.6*far.a+.2)*.4)
		var turned=Vector2(a.dot(Vector2(.799,.602)),a.dot(Vector2(-.602,.799)))
		var wide=look(1,turned*.079+.045*Vector2(bed.r-.5,bed.g-.5))
		var at=up*R
		var grain=Vector2(at.dot(Vector3(.845,.0,.535)),.98*at.y-.195*at.z)*.264+.42*Vector2(bed.r-.5,bed.g-.5)+.058*Vector2(row.r-.5,row.g-.5)
		var base=grain.floor()
		var f=grain-base
		var loam=look(2,(base+f*f*(Vector2(3.,3.)-2.*f)+Vector2(.5,.5))/1024.).r
		var sunlit=smoothstep(.22,.74,bed.a*.36+bed.g*.38+row.b*.26)
		var md=.57*row.g+.43*row.b
		var dry=smoothstep(.30,.69,.52*loam+.25*bed.b+.16*bed.g+.07*row.a)
		var parch=dry*.62+.30*(wide.a-.45)+.16*(1.-md)-.13*season[2]
		var gold=clampf(smoothstep(.26,.70,parch)-.35*(1.-smoothstep(.34,.66,parch)),.0,1.)
		var green=Vector3(.036,.074,.019).lerp(Vector3(.094,.136,.031),.55*sunlit+.45*wide.b).lerp(Vector3(.052,.112,.030),.50*season[2]+.18*bed.r)
		var straw=Vector3(.108,.094,.030).lerp(Vector3(.238,.192,.075),.60*wide.b+.40*wide.a)
		var tint=Vector3(map.tint[0],map.tint[1],map.tint[2])
		out=(green*tint).lerp(straw*(Vector3.ONE+tint)*.5,gold)
		out=out.lerp(Vector3(.275,.172,.090),season[0]*.64)
		if dress[2]>.0:
			var pile=smoothstep(.42,.70,.50*far.b+.30*bed.r+.25*row.g)
			out=out.lerp(Vector3(.360,.150,.030)*.95,dress[2]*pile*.5)
		if dress[3]>.0:
			var moor=smoothstep(.46,.66,.55*far.a+.45*bed.b)
			out=out.lerp(Vector3(.170,.088,.140),dress[3]*moor*.45)
		return out

	# ---- planting

	func sow()->Array:
		var began=Time.get_ticks_msec()
		rng.seed=hash([map.id,"flora"])
		ways=Maps.TURNS[map.turn]
		home=Vector2(map.home[0],map.home[1])
		for item in [[broad,.052],[smaller,.14],[ragged,.42]]:
			item[0].seed=rng.randi()&0xffff
			item[0].frequency=item[1]
			item[0].noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			item[0].fractal_octaves=2
		ready_maps()
		gather()
		var nx=int(map.shore/CELL)
		var ny=int(56./CELL)
		for y in range(-ny,ny+1):
			for x in range(-nx,nx+1):
				var p=(Vector2(x,y)+Vector2(rng.randf_range(-.5,.5),rng.randf_range(-.5,.5)))*CELL
				var h=height(p)
				if h<-.12:continue
				var place=Maps.fold(map,p)
				if place[2]!=0:continue
				var q:Vector2=place[0]
				var grade=Vector2(height(p+Vector2(.5,0))-h,height(p+Vector2(0,.5))-h).length()*2.
				if h>.3:land+=1
				if grade>.50:continue
				var near=INF
				for gate in gates:near=minf(near,p.distance_to(gate))
				# The dotted ring of a gate (3.95 m, main.gd) shows who holds it: nothing grows in or over it.
				if near<4.6 or place[1]<.12:continue
				var hearth=q.distance_to(home)
				if hearth<4.6:continue
				var values=[.5+.62*broad.get_noise_2dv(q),.5+.62*smaller.get_noise_2dv(q),.5+.62*smaller.get_noise_2d(q.x+170.,q.y-90.)]
				var inside=groups_at(q)
				var water=fresh(q)
				var open=Maps.open_ground(map,q)
				var shade=.0
				var cell=Vector2i((p/1.6).floor())
				for d in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
					if trees.has(cell+d):shade=1. if d==Vector2i.ZERO else maxf(shade,.6)
				# Trodden round the hearths and in front of a gate: thinner and lower.
				var room=smoothstep(4.6,9.,hearth)*smoothstep(4.4,6.6,near)
				# The tops of the great rocks stay rock.
				var top=1.-smoothstep(1.7,2.5,h)
				var rubbly=stony(p)   # enough stones already
				for i in layers.size():
					var layer:Dictionary=layers[i]
					var chance:float=layer.n*(.35+.65*room)*top
					var grown=1.
					var by:String=layer.get("by","")
					var lo=.30
					var hi=9.
					match by:
						"fresh":
							if water>1.5:continue
							lo=-.10
							hi=.62
							chance*=smoothstep(.50,.62,values[2])
						"oasis":
							grown=1.-smoothstep(1.4,3.2,water+1.3*ragged.get_noise_2dv(q*.6))
							chance*=grown
						"sea":
							if water<2.2:continue
							lo=.26
							hi=.86
							chance*=smoothstep(.40,.62,values[1])
						"wood":chance*=maxf(shade,.0)*(1.-.6*open)
						"wild":chance*=1.-.93*open
					if layer.k in ["fallen","snag","stones","fir"] and grade>.38:continue
					if layer.k in SMALL:lo=minf(lo,.18)
					elif hearth<6.5 and layer.k in ["cactus","snag","fallen","fir","shrub","thorn","berry"]:continue
					if layer.k in ["stones","pebbles","shrub","berry","fir"]:
						if near<5.6:continue
						chance*=1.-(smoothstep(6.,16.,rubbly) if layer.k in ["stones","pebbles"] else smoothstep(14.,30.,rubbly))
					if h<lo or h>hi or chance<=.0:continue
					if layer.has("g"):grown=inside.get(layer.g+(str(layer.of) if layer.has("of") else ""),.0)
					elif layer.has("in"):grown=patch(layer["in"],values)
					if layer.get("g","") in ["drift","straw"]:chance*=pow(grown,1.3)
					elif layer.has("g") or layer.has("in"):chance*=sqrt(grown)
					if rng.randf()>=chance:continue
					tally[layer.k]=tally.get(layer.k,0)+1
					put(i,layer,q,open,lerpf(.62,1.,grown)*lerpf(.72,1.,room),grade)
					break
		var out=[]
		for key in bins:
			var b=bins[key]
			var all:PackedFloat32Array=b.kept.duplicate()
			all.append_array(b.rest)
			out.append({"layer":key.z,"kept":b.kept,"all":all,"box":b.box.grow(1.6)})
		if OS.get_cmdline_user_args().has("flora"):
			print("FLORA SOWN ",map.id," ",Time.get_ticks_msec()-began," ms, places ",land,", flowers on ",snappedf(100.*(tally.get("flower",0)+tally.get("spike",0))/maxf(1.,land),.1)," percent, one share: ",tally)
		return out

	func put(i:int,layer:Dictionary,q:Vector2,open:float,grown:float,grade:float):
		var tall:float=layer.get("calm",.66)
		var size:float=lerpf(layer.size[0],layer.size[1],rng.randf())*lerpf(1.,tall,open)
		if layer.k not in ["stones","snag","fallen","cactus","pebbles"]:size*=grown
		var spin=rng.randf()*TAU
		var rank=rng.randf()
		var lot=rng.randf()
		var own=float(rng.randi()%60)
		var phase=rng.randf()*1.2
		var mix_=rng.randf()
		var tint=Color.WHITE
		var ground:bool=layer.k not in ["fallen","snag","stones","shrub","fir"]
		if layer.k=="fallen" or layer.k=="snag":
			tint=Color(.95,.86,.76)*lerpf(.8,1.15,mix_)
			if map.look=="volcano":tint=Color(.30,.27,.27)*lerpf(.7,1.3,mix_)
		elif layer.k=="stones":
			var d=lerpf(.62,.95,mix_)
			tint={"desert":Color(1.02,.80,.58),"volcano":Color(.36,.33,.33),"steppe":Color(.92,.82,.68)}.get(map.look,Color(.80,.80,.78))*d
		else:
			var v=lerpf(.40,.60,mix_)
			tint=Color(v,v,v)
		tint.a=rank
		for o in ways:
			var c=Maps.turn(o,q)
			if free_ground.any(func(s):return s[0].distance_to(c)<s[1]+size*.5):continue
			if layer.k!="pebbles" and paved.has(Vector2i((c*2.).floor())):continue
			var narrow=cos(c.y/R)
			# A metre of the chart is shorter near the poles.
			if lot>narrow*1.12:continue
			var lon=c.x/R
			var lat=c.y/R
			var up=Vector3(sin(lon)*cos(lat),-sin(lat),cos(lon)*cos(lat))
			var east=Vector3(cos(lon),.0,-sin(lon))
			var south=east.cross(up)
			var turned=spin+Vector2(o[0],o[2]).angle()
			if ground:
				var t=soil(c,height(c),up,grade)
				tint=Color(t.x,t.y,t.z,rank)
			var bx=east*cos(turned)+south*sin(turned)
			var bz=bx.cross(up)
			var by=up
			var foot=R
			match layer.k:
				"stones":foot+=size*.12
				"fallen":
					# Lies on its side, half its boughs in the grass.
					by=bx*.98+up*.17
					by=by.normalized()
					var side=bz
					bx=side.cross(by).normalized()
					bz=side
					foot+=size*.10
				"snag":foot+=size*.74
			if layer.k in ["shrub","fir"]:foot-=.03
			var root=up*foot
			bx*=size
			by*=size*(1. if layer.k!="stones" else .85)
			bz*=size
			var row=PackedFloat32Array([bx.x,by.x,bz.x,root.x,bx.y,by.y,bz.y,root.y,bx.z,by.z,bz.z,root.z,tint.r,tint.g,tint.b,tint.a,c.x,c.y,own,phase])
			var ky=floori(c.y/CHUNK)
			var key=Vector3i(floori(c.x*cos((ky+.5)*CHUNK/R)/CHUNK),ky,i)
			if !bins.has(key):bins[key]={"kept":PackedFloat32Array(),"rest":PackedFloat32Array(),"box":AABB(up*(R+height(c)),Vector3.ZERO)}
			var b=bins[key]
			b.box=b.box.expand(up*(R+height(c)))
			if rank<KEEP:b.kept.append_array(row)
			else:b.rest.append_array(row)
