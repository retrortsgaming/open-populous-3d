extends RefCounted

# Fair maps for the mode "shared": 2, 3 or 4 tribes that all start alike.
# Only one home and what belongs to it is drawn by hand. The same land is then
# turned or mirrored about the middle, once for each tribe, hills, trees and
# water included. So nobody can be better off. Every PC builds the map from
# the seed alone.
# Places are chart points (Vector2), as everywhere else in the game.
const REV=7
# How the land repeats, one line per row: x' = a*x+b*y, y' = c*x+d*y.
# People walk in eight directions, so a way costs up to 8 percent more at some
# angles. Turned by 7.5 degrees, all three tribes meet good and bad ones alike.
const TURNS={
	"two":[[1.,.0,.0,1.],[-1.,.0,.0,-1.]],
	"three":[[.9914448613738104,-.13052619222005157,.13052619222005157,.9914448613738104],
		[-.6087614290087207,-.7933533402912352,.7933533402912352,-.6087614290087207],
		[-.3826834323650898,.9238795325112867,-.9238795325112867,-.3826834323650898]],
	"four":[[1.,.0,.0,1.],[.0,-1.,1.,.0],[-1.,.0,.0,-1.],[.0,1.,-1.,.0]],
	"mirror":[[1.,.0,.0,1.],[-1.,.0,.0,1.],[-1.,.0,.0,-1.],[1.,.0,.0,-1.]]}
# land   [x, y, half width, half height]
# road   [x, y, x, y, half width, bend]
# hill   [x, y, radius, height], a fifth number: how much of the top is flat (0 to .8)
# river  like road, but water. A seventh number rounds both ends, .3 or more also lets them run out thin
# lava   like river, but filled with molten rock: closed for people and boats
# lake   [x, y, half width, half height], a fifth number: how steep the bank is (.8), .36 = a pool with a soft shore
# dam    like road, but laid after the water. A seventh number: how high it is at most,
#        .34 is a ford, a bar of wet sand. An eighth, 1: both ends run out under water
# isle   like land, but after the water
# gate   [x, y], own: one for every tribe, or for every gap between two tribes. gate2 the same.
# wood   more or fewer trees than the land has elsewhere. trees: other trees than there (LANDS)
# yard   how far the level ground of the village reaches, instead of YARD
# beach  so many metres nearer to the hearth the sea begins
# plain  [x, y, half width, half height]: level open ground with soft swells, for big battles.
#        Laid over land and hills, before ridges and water. Hardly a tree grows there.
# grove  share of the trees that stay on a plain or a glade (.05)
# copse  [x, y, radius, extra]: trees stay here although it is a plain, an oasis for example.
#        extra: so many more tries for palms. The place must lie in the half of the home
# glade  [x, y, half width, half height]: the trees stand back here, the ground stays as it is
# ridge  [x, y, x, y, half width, height, bend, how much of the top is flat (0 to .8),
#        height left at the far end (1 = all)]:
#        a long wall of rock. A gap between two of them is a pass or a gorge.
# reef   [x, y, half width, half height, depth]: a shoal of light sand under the water,
#        turquoise from far away. Boats cross it (depth .5 or more)
# high   how high the gate in the middle stands, instead of 1.12
# skirt  how far from it the ground has come down to the land around, instead of 5.9
# lift   how much higher than elsewhere the lava lake of the burning mountain lies
# rag    how ragged the coasts are, 1 as before, up to 2.5
# rise   how steep the coasts come out of the water: 1 low cliffs, .35 wide beaches
# trails [[half width, [x, y], [x, y], ...], ...]: old roads painted on the sand, for the eye alone
#        (old_roads.gd). An end at a gate or on a point of another trail joins it, any other runs out
# hour   the light a match begins with, a key of HOURS. From there the day goes on. air: single values of it changed
# outline the coast seen from space, in one word. No two maps share outline, country and hour
# large  more of the planet is played: up to WIDE_SHORE to both sides, or fuller land
# wide   false: a large map that ends at SHORE all the same
# retired  no longer offered to players (Great Plain took its place), only the tests still play it
# boats  every tribe has an island of its own with its own gate, all else is reached by boat.
#        An isle is not moved by the seed: a gate on it stays in its middle
# land   what the country looks like, a key of LANDS
const MAPS=[
	{"id":"twin_valleys","name":"Twin Valleys","size":2,"look":"green","hour":"morning","outline":"spine","turn":"two","seed_base":562,"oaks":.08,"wood":1.05,"rag":1.3,
		"home":[-36.,-7.],"gate":[-17.,-18.],"middle":true,
		"land":[[-19.,-15.,14.,12.],[-8.,-7.,12.,12.],[-15.,17.,11.,12.],[-8.,-26.,13.,9.],[-33.,9.,10.,10.],[13.,-31.,7.,8.],[2.,-9.,10.,11.],[8.,-15.,9.,10.],[-25.,.0,13.,9.],[-25.,7.,9.,7.],[-44.,-17.,8.,7.]],
		"road":[[-36.,-7.,-17.,-18.,4.8,-1.6],[-17.,-18.,.0,.0,4.8,1.],[-17.,-18.,12.,-25.,4.8,-1.],[-36.,-7.,-14.,3.,4.8,2.4],[-14.,3.,.0,.0,4.6,.4],[-14.,3.,-12.,25.,4.4,-1.6]],
		"hill":[[-29.,-26.,5.4,2.6],[-46.,-19.,5.,2.2],[-34.,14.5,5.,2.4]],
		"ridge":[[6.2,-9.4,9.8,-19.4,4.4,3.6,1.2,.25],[13.4,-31.,14.6,-40.,4.8,4.8,.0,.25]],
		"river":[[-26.,40.,-24.5,17.,3.,1.6]],
		"lake":[[-24.,15.,4.4,4.],[-21.4,-6.9,3.6,2.4,.36],[-18.6,-5.2,2.6,2.1,.36]],
		"glade":[[-19.,-12.,15.,11.],[-7.,1.,9.,7.],[3.,-25.,9.,3.6],[-12.,25.,7.,3.6],[-15.,13.,3.4,9.]]},
	{"id":"moon_lake","name":"Moon Lake","size":2,"look":"snow","hour":"moonlight","outline":"ring","turn":"two","seed_base":763,
		"home":[-38.,-2.],"gate":[-26.,-20.],"gate2":[-7.,29.],"middle":true,
		"land":[[-27.,-20.,12.,10.],[-10.,-28.,13.,8.5],[-28.,18.,12.,10.],[-10.,28.,13.,8.5],[-20.,33.,9.,7.5],[-10.5,-36.,12.,7.],[-31.5,-27.,9.5,8.5],[-34.,22.5,9.5,8.]],
		"road":[[-38.,-2.,-26.,-20.,5.,1.],[-26.,-20.,-7.,-28.5,5.,-1.4],[-7.,-28.5,7.,-29.,5.,.0],[-38.,-2.,-27.,17.,5.,-1.],[-27.,17.,-7.,29.,5.,1.4]],
		"hill":[[-30.,-27.,6.,3.4],[-33.,22.,6.,3.],[-19.,33.,5.6,2.8]],
		"ridge":[[-17.,-35.,-4.,-37.,3.4,3.6,-.6,.2]],
		"lake":[[.0,.0,23.,18.5]],
		"dam":[[-27.,3.,.0,.0,2.3,5.5]],
		"isle":[[.0,.0,8.6,8.],[-9.,-11.,2.6,2.1]],
		"glade":[[.0,.0,8.8,7.8]],"grove":.12},
	{"id":"long_caravan","name":"Long Caravan","size":2,"look":"desert","hour":"afternoon","outline":"ribbon","turn":"two","seed_base":318,"large":true,"rag":1.15,"air":{"low":.42,"gold":.45},
		"home":[-65.,9.],"gate":[-39.,1.],"gate2":[-15.,24.5],"middle":true,
		"land":[[.0,.0,47.,25.],[-20.,29.,21.,15.],[-1.5,26.,7.,6.],[-30.,16.,10.,9.],[-46.,12.,18.,15.],[-54.,-9.,13.,10.]],
		"road":[[-65.,9.,-39.,1.,6.,1.],[-65.,9.,-42.,20.,5.,1.],[-42.,20.,-15.,24.5,5.4,-1.],[-39.,1.,.0,.0,6.,.0]],
		"hill":[[-55.,-13.,6.4,3.4,.55],[-49.,26.,5.6,2.6,.5]],
		"plain":[[.0,.0,45.,24.],[-20.,23.,18.,10.]],
		"ridge":[[-31.,39.5,-12.,41.,4.,3.,-1.,.5],[-29.,-8.,-12.,-18.,8.,1.7,3.4,.0],[-33.,11.5,-18.,13.5,7.,1.4,-2.2,.0]],
		"lake":[[-35.5,23.5,3.6,2.4,.36],[-38.2,25.,2.4,1.9,.36],[-5.,14.,3.4,2.3,.36],[-7.8,15.3,2.4,1.8,.36]],
		"copse":[[-36.,24.,6.6],[-6.,14.5,7.4,70]],
		"trails":[[1.,[-62.4,8.7],[-55.,9.],[-47.,5.6],[-39.,1.],[-30.,-1.8],[-21.,-1.2],[-12.,2.1],[-5.5,2.3],[.0,.0]],
			[.6,[-55.,9.],[-51.4,13.],[-46.6,17.6],[-41.8,20.6],[-35.2,19.4],[-28.4,20.4],[-21.4,23.2],[-15.,24.5]],
			[.6,[-12.,2.1],[-10.4,6.6],[-11.8,11.2],[-13.6,16.4],[-15.2,20.4],[-15.,24.5]],
			[.5,[-10.4,6.6],[-7.6,8.8],[-5.6,10.9]]]},
	{"id":"two_shores","name":"Two Shores","size":2,"look":"coast","hour":"grey","outline":"coasts","turn":"two","seed_base":654,"boats":true,"rag":1.7,"air":{"mist":.14},
		"home":[-41.,4.],"gate":[-29.,-14.],"gate2":[2.,-29.],"middle":true,
		"land":[[-29.,-14.,11.5,10.],[-22.,-23.,9.,7.],[-29.,19.,11.,9.],[-21.,25.,8.,6.],[-47.,-13.,9.,8.],[-29.,3.,7.,8.],[-38.,-7.,8.,7.]],
		"road":[[-41.,4.,-29.,-14.,5.,1.4],[-41.,4.,-29.,19.,4.8,-1.4],[-41.,4.,-47.,-13.,4.4,1.2],[-47.,-13.,-29.,-14.,4.4,-1.2],[-29.,19.,-28.,3.,4.2,.8],[-28.,3.,-29.,-14.,4.2,.8]],
		"hill":[[-31.,23.,7.,3.8],[-48.,-16.,6.,3.],[-20.,-24.,5.6,3.4],[-19.,26.,4.6,2.6],[-27.,.5,4.4,2.]],
		"isle":[[.0,.0,7.6,7.2],[-6.4,4.2,5.4,4.2],[2.,-29.,8.4,7.],[-12.5,-9.5,3.8,3.],[-13.,14.,3.4,2.8],[-15.,-37.,4.2,3.],[-36.,36.,4.6,3.2],[-60.,24.,4.,3.4]]},
	{"id":"three_peaks","name":"Three Peaks","size":3,"look":"snow","hour":"dawn","outline":"star","turn":"three","seed_base":207,"face":-1.,"rag":1.6,"high":3.3,
		"home":[35.,.0],"gate":[18.,10.],"middle":true,
		"land":[[.0,.0,17.5,17.5],[21.,.0,11.,10.],[15.,13.5,10.,8.5],[15.,26.,12.,11.],[20.,35.,8.,8.]],
		"road":[[35.,.0,18.,10.,5.2,.0],[18.,10.,.0,.0,4.8,.0],[35.,.0,20.,-5.,4.8,.0],[35.,.0,26.,32.,4.8,-5.]],
		"hill":[[.0,.0,13.,.75,.5],[14.,26.,10.5,7.6,.05],[18.,33.,6.,2.6,.0]],
		"ridge":[[11.,20.,6.4,11.,3.4,3.2,.0,.2]],
		"river":[[.0,62.,1.5,33.,4.8,.0,.3]],
		"lake":[[25.2,12.4,3.3,3.5]]},
	{"id":"fire_mountain","name":"Fire Mountain","size":3,"look":"volcano","hour":"dusk","outline":"claw","turn":"three","seed_base":941,"rag":1.8,"lift":3.9,"air":{"night":.12,"low":.68},
		"home":[-37.,.0],"gate":[-11.,-19.],"gate2":[-26.,-13.5],"middle":false,"fire":true,
		"land":[[.0,.0,24.,24.],[-26.,.0,12.,14.],[-17.,-29.,9.,12.]],
		"road":[[-37.,.0,-11.,-19.,5.,3.],[-37.,.0,-11.,19.,5.,-3.],[-20.,-10.,-20.,10.,4.,2.]],
		"hill":[[.0,.0,15.5,2.25,.24]],
		"ridge":[[-14.5,-25.,-22.,-39.,4.4,4.8,1.6,.0,.16]],
		"lava":[[-19.5,-10.5,-19.5,10.5,2.1,-3.2,.6]]},
	{"id":"coral_ring","name":"Coral Ring","size":3,"look":"tropic","hour":"noon","outline":"atoll","turn":"three","seed_base":331,"face":-1.,"boats":true,"rag":1.4,"rise":.4,"beach":2.6,"yard":[11.4,13.6],
		"home":[41.,.0],"gate":[24.,2.],"gate2":[8.8,19.6],"middle":true,
		"land":[[31.4,4.,12.8,13.],[41.,13.,11.,10.],[38.,-12.,11.,9.]],
		"road":[[41.,.0,24.,2.,5.,1.],[41.,.0,41.,14.,4.6,1.],[41.,14.,24.,2.,4.4,1.],[41.,.0,37.,-13.,4.4,.6]],
		"hill":[[37.,-15.,5.4,3.2,.1],[43.,16.,4.6,2.2,.2]],
		"isle":[[.0,.0,8.4,7.8],[8.8,19.6,7.6,7.2]],
		"dam":[[14.4,-6.2,14.8,2.6,1.3,-1.,.29,1.],[13.6,33.8,32.,30.2,1.9,-3.2,.31,1.]],
		"reef":[[.0,.0,22.5,22.5,.62],[22.8,33.,11.6,7.,.6],[36.,3.,17.5,18.5,.8]]},
	{"id":"dry_wells","name":"Dry Wells","size":3,"look":"desert","hour":"noon","outline":"canyon","turn":"three","seed_base":429,"face":-1.,"rag":1.5,
		"home":[37.,.0],"gate":[21.,1.],"gate2":[18.,31.2],"middle":true,
		"land":[[.0,.0,20.,20.],[21.,.0,15.,14.],[13.,22.,14.,13.],[22.,37.,12.,10.],[32.,17.,11.,10.]],
		"road":[[37.,.0,21.,1.,5.,.0],[21.,1.,.0,.0,4.6,.0],[37.,.0,18.,31.2,5.,-5.],[18.,31.2,-18.,31.2,5.,-4.]],
		"hill":[[12.,20.5,9.4,4.4,.62],[24.,41.,7.4,2.7,.3],[27.,14.5,4.,2.4,.45]],
		"ridge":[[11.,8.8,25.,9.8,3.4,2.7,.6,.4],[13.,-7.2,26.,-9.6,3.2,2.6,-.6,.4]],
		"lake":[[5.,8.4,2.5,2.]],
		"trails":[[.85,[34.6,.0],[28.,1.8],[21.,1.],[13.6,-1.2],[6.6,.9],[.0,.0]],
			[.55,[13.6,-1.2],[10.4,2.4],[7.3,4.9]],
			[.55,[34.6,.0],[34.4,6.4],[33.6,12.4],[31.6,17.],[30.2,21.],[26.2,24.4],[21.4,26.],[19.,28.6],[18.,31.2]]]},
	{"id":"three_rivers","name":"Three Rivers","size":3,"look":"green","hour":"evening","outline":"rivers","turn":"three","seed_base":588,"face":-1.,"large":true,"yard":[11.6,13.8],"beach":1.2,"wood":.68,"tint":[1.24,1.05,.74],"oaks":-3.,"trees":"leafy","grove":.16,"high":1.8,"skirt":12.,
		"home":[42.4,-1.],"gate":[20.,-23.],"middle":true,
		"land":[[.0,.0,24.,24.],[30.,.0,16.,18.],[32.,20.,14.,12.],[22.,34.,14.,11.],[30.,-20.,14.,12.],[21.,-36.,13.,10.]],
		"road":[[42.4,-1.,20.,-23.,6.,2.],[20.,-23.,.0,.0,6.,.0],[42.4,-1.,30.,38.,5.,-3.]],
		"hill":[[36.,17.,5.,2.2,.2],[33.,-24.,5.4,2.4,.2]],
		"plain":[[.0,.0,19.5,19.5],[29.,-6.,12.,13.]],
		"river":[[30.,56.,17.5,16.5,2.6,2.4,.0],[17.5,16.5,22.4,2.,2.3,-1.6,.0],[22.4,2.,17.,-12.5,1.9,-1.4,.15]],
		"lake":[[16.9,16.6,3.7,3.7]],
		"dam":[[19.,45.,33.,41.,2.4,.0,.34]]},
	{"id":"four_corners","name":"Four Corners","size":4,"retired":true,"look":"desert","hour":"morning","outline":"square","turn":"mirror","seed_base":825,
		"home":[-36.,-19.],"gate":[-17.,-10.],"middle":true,
		"land":[[-17.,-10.,10.,8.],[.0,.0,13.,9.],[-38.,.0,8.,8.],[.0,-23.,10.,7.]],
		"road":[[-36.,-19.,-17.,-10.,4.8,1.4],[-17.,-10.,.0,.0,5.,-1.],[-36.,-19.,-38.,.0,4.6,-1.2],[-36.,-19.,.0,-23.,4.4,2.6],[-17.,-10.,.0,-23.,4.2,1.2],[-38.,.0,-17.,-10.,4.,1.6]],
		"hill":[[-28.5,-11.5,4.4,2.,.45],[-7.,-14.,5.4,2.7,.5],[-41.,.0,5.,1.3,.5],[.0,-25.,5.6,1.4,.5],[-11.,.0,4.6,.9,.45]],
		"lake":[[-24.,-1.5,6.4,4.],[-20.,-17.,5.,2.2]]},
	{"id":"the_wheel","name":"The Wheel","size":4,"look":"green","hour":"mist","outline":"wheel","turn":"four","seed_base":476,"tint":[.94,1.06,1.06],"oaks":.0,"rag":.5,
		"home":[-27.5,-27.5],"gate":[-38.8,-10.2],"middle":true,
		"land":[[.0,.0,39.,39.],[-30.,.0,9.,10.],[-39.,-10.,9.,8.4]],
		"road":[[-27.5,-27.5,-38.8,-10.2,5.,-2.],[-38.8,-10.2,-29.,.0,4.6,.0],[-29.,.0,-27.5,27.5,5.,3.]],
		"hill":[[-41.,-1.,4.2,3.2],[-36.,11.,5.4,3.4],[-19.,-35.,4.,1.6]],
		"lake":[[.0,.0,23.5,23.5]],
		"dam":[[-30.,-4.,.0,.0,2.9,-3.4]],
		"isle":[[.0,.0,9.,9.],[-11.6,-11.6,2.8,2.4]]},
	{"id":"white_pass","name":"White Pass","size":4,"look":"snow","hour":"bluenight","outline":"ranges","turn":"mirror","seed_base":147,"large":true,"grove":.12,
		"home":[-55.,-34.],"gate":[-27.,-14.],"gate2":[.0,-29.],"middle":true,
		"land":[[.0,.0,58.,16.],[-32.,-24.,28.,20.],[.0,-29.,16.,14.],[-54.,-14.,13.,12.]],
		"road":[[-55.,-34.,-27.,-22.,5.,1.6],[-27.,-22.,.0,-29.,5.,1.],[-27.,-24.,-27.,.0,3.6,.0],[-27.,.0,.0,.0,5.,.0],[-55.,-34.,-28.,-39.,4.6,1.],[-28.,-39.,.0,-29.,4.4,-1.]],
		"hill":[[-20.,-42.,6.,3.2],[-66.,-22.,6.,3.],[-40.5,-29.,4.6,3.2,.1],[-42.,-14.6,4.4,3.,.0],[-57.,-15.6,4.,2.4,.0],[-14.4,-15.6,3.8,2.6,.0]],
		"ridge":[[-68.,-15.,-52.,-16.,4.2,3.4,1.4,.15],[-47.,-15.5,-33.8,-13.,4.2,4.2,-1.4,.2],[-20.2,-12.4,-12.6,-16.4,4.2,3.9,-.8,.2],[-8.8,-12.4,.0,-14.4,4.2,3.5,.4,.2,.5],[-1.8,-44.,-2.6,-37.,3.6,2.4,.8,.2]],
		"river":[[-94.,.0,-40.,.0,3.2,.0],[-48.,-28.8,-37.,-20.4,1.7,1.4,.4]],
		"lake":[[-66.,.0,17.,4.8],[-36.,.0,7.,3.4]],
		"glade":[[.0,.0,24.,8.],[-14.,-27.,13.,6.]]},
	{"id":"red_river","name":"Red River","size":4,"look":"autumn","hour":"afternoon","outline":"banks","turn":"mirror","seed_base":733,"rag":1.6,"rise":.6,
		"home":[-39.,-27.],"gate":[-13.,-20.],"gate2":[-28.,.0],"middle":true,
		"land":[[.0,-26.,20.,17.],[-20.,-25.,17.,17.],[-40.,-20.,14.,12.]],
		"road":[[-39.,-27.,-13.,-20.,5.,3.4],[-39.,-27.,-31.,-12.,5.,-1.],[-13.,-20.,.0,-15.,5.,.0],[-39.,-27.,-22.,-34.,4.6,-.6],[-22.,-34.,.0,-26.,4.6,.8]],
		"hill":[[-21.,-38.,6.,3.2],[-9.,-29.,5.,2.4],[-6.,-13.6,3.6,2.],[-43.,-13.,4.6,2.2]],
		"river":[[-66.,.0,.0,.0,8.8,.0],[-26.6,-18.8,-15.5,-5.,1.9,-1.8]],
		"lake":[[-12.,-7.6,6.6,3.4],[-19.,-9.4,3.4,2.8],[-38.,-7.4,5.,3.]],
		"dam":[[-32.4,-18.5,-28.,.0,2.6,-1.4,.27],[.0,-17.,.0,.0,2.7,.0,.27]],
		"isle":[[.0,.0,8.,5.6],[-6.6,-2.2,4.4,3.2],[-28.,.0,6.8,5.4]],
		"reef":[[.0,-9.5,9.,5.,.35],[-29.5,-8.5,7.,4.6,.35]]},
	{"id":"great_plain","name":"Great Plain","size":4,"look":"steppe","hour":"sunset","air":{"low":.87},"outline":"hide","turn":"four","seed_base":391,"large":true,"rag":1.,"beach":1.6,
		"home":[-35.,-35.],"gate":[-23.,-14.],"middle":true,
		"land":[[.0,.0,31.,31.],[-26.,-26.,18.,18.],[-40.,-21.,10.,9.],[-21.,-40.,9.,10.]],
		"road":[[-35.,-35.,-23.,-14.,6.,1.],[-35.,-35.,-14.,-23.,6.,-1.]],
		"hill":[[-29.,-44.,5.,3.,.3],[-46.,-22.,4.4,2.8,.3]],
		"plain":[[.0,.0,33.,33.]],
		"ridge":[[-4.6,-19.6,-6.6,-20.6,3.5,3.7,.0,.36],[-10.4,-21.4,-10.,-21.8,2.4,1.7,.0,.3],[-15.,-41.,-12.5,-31.,3.6,3.6,1.,.35],[17.,-39.,14.,-32.,3.6,2.8,-1.,.35]]},
	{"id":"trade_winds","name":"Trade Winds","size":4,"look":"tropic","hour":"sunrise","air":{"low":.5},"outline":"chain","turn":"mirror","seed_base":512,"large":true,"wide":false,"boats":true,"rag":1.3,"rise":.55,
		"home":[-45.4,-32.2],"gate":[-31.6,-17.4],"gate2":[-27.4,.0],"middle":true,
		"land":[[-34.,-21.,11.,9.],[-50.,-22.,11.,9.],[-36.,-36.,11.,7.],[.0,.0,9.,6.8],[-9.4,.0,5.8,7.6],[-12.8,.0,3.,3.4],[-29.6,.0,10.,7.]],
		"road":[[-45.4,-32.2,-31.6,-17.4,5.,1.2],[-45.4,-32.2,-50.,-21.,5.,-1.],[-50.,-21.,-31.6,-17.4,4.6,-1.],[-45.4,-32.2,-35.,-37.,4.6,.6]],
		"river":[[-68.,-48.2,-24.,-48.2,3.,.0]],
		"hill":[[-55.,-17.,4.6,3.,.2],[-33.,-38.,5.,3.],[-34.4,.0,4.4,1.8,.1],[-10.4,.0,5.,.7,.1]],
		"lake":[[-27.,-30.,5.,4.4],[-43.,-13.,4.,3.4],[.0,-10.6,4.6,4.]],
		"isle":[[-50.,.0,5.,3.4],[-15.5,-16.5,3.4,2.7],[-4.6,-23.6,2.6,1.9],[-8.6,-30.,3.8,2.7],[-17.,-41.,4.,2.8]],
		"reef":[[.0,.0,38.,11.,.62],[-41.,-28.,18.,16.,.85],[.0,-28.5,14.,6.,.6]]}
]
# What a country looks like. Nothing here changes a rule: the same wood, light and
# speed everywhere. (More trees or fewer are the same for every tribe of a map.)
# tint   green of the turf
# dress  what covers it: sand, ash, fallen leaves, heather (globe.gdshader land_dress)
# trees  broad, fir or palm: shares, the first number is for land by the water
# wood   how dense, 1 as in the free game      rocks  share of stones
# brush  bushes under the trees, flowers       turning  leaves in autumn colours, below 0 burnt wood
# smoke  how thick the smoke of the mountain hangs over the whole land (sky.gdshader)
# sky    see sky()
const LANDS={
	"green":{"word":"Summer","tint":[1.,1.,1.],"dress":[.0,.0,.0,.0],"wood":1.,"rocks":.12,"brush":1.,"flowers":.73,"season":[.0,.0,.45]},
	"snow":{"word":"Winter","tint":[.9,1.,1.],"dress":[.0,.0,.0,.0],"season":[.0,1.,.0],"trees":"fir","wood":1.05,"rocks":.15,"brush":.3,"flowers":.2,"oaks":-20.},
	"desert":{"word":"Desert","tint":[1.25,1.02,.62],"dress":[1.,.0,.0,.0],"season":[1.,.0,.0],"trees":"leafy","wood":.44,"rocks":.24,"brush":.10,"flowers":.12,"oaks":.55,"bare":true},
	"autumn":{"word":"Autumn","tint":[1.42,.98,.50],"dress":[.0,.0,1.,.0],"season":[.1,.0,.0],"trees":"mixed","wood":1.1,"rocks":.09,"brush":1.,"flowers":.35,"turning":1.,"oaks":-20.},
	"volcano":{"word":"Ash fall","tint":[1.0,.82,.62],"dress":[.0,.84,.0,.0],"season":[.55,.0,.0],"wood":.62,"rocks":.34,"brush":.35,"flowers":.0,"oaks":-20.,"bare":true,"turning":-.42,"smoke":.88},
	"coast":{"word":"Sea wind","tint":[.80,.98,.90],"dress":[.0,.0,.0,1.],"season":[.0,.0,.25],"trees":"mixed","wood":.72,"rocks":.30,"brush":.7,"flowers":.45,"oaks":-20.},
	"steppe":{"word":"Steppe","tint":[1.95,1.32,.72],"dress":[.0,.0,.0,.6],"season":[.45,.0,.0],"trees":"leafy","wood":.42,"rocks":.10,"brush":.35,"flowers":.35,"oaks":-20.},
	"tropic":{"word":"Tropics","tint":[.80,1.16,.92],"dress":[.0,.0,.0,.0],"season":[.0,.0,.8],"trees":"leafy","wood":1.15,"rocks":.10,"brush":1.,"flowers":.85,"oaks":1.3}}
# The hour a match begins with. It is the face of the map, so it goes slowly for the first
# minutes. Then the day moves on: see day(). For the eye alone, no rule asks for it (climate.gd law()).
# at    its place in the round of one day and night, in seconds (DAY)
# night 0 to .8, more hides people    low  how low the sun stands: .4 long shadows, .9 red sky
# dawn  1 first light, rose and pale; 0 last light, orange and violet
# gold  how golden the sky is, for the hours before sunset
# rain  steady, snow in a land of snow   shower  one that passes every few minutes   mist  0 to 1   wind  0 to 1
#       These four are the weather of the map and stay all day and night.
const HOURS={
	"morning":{"at":85.,"word":"Fresh morning","start":"Starts in the morning","low":.18,"dawn":1.,"shower":.5,"mist":.15},
	"noon":{"at":230.,"word":"Bright noon","start":"Starts at noon","low":.0},
	"afternoon":{"at":420.,"word":"Late afternoon","start":"Starts in the afternoon","low":.35},
	"evening":{"at":490.,"word":"Golden evening","start":"Starts in the evening","low":.47,"gold":1.},
	"sunset":{"at":540.,"word":"Sunset","start":"Starts at sunset","low":.80},
	"dusk":{"at":592.,"word":"Dusk","start":"Starts at dusk","low":.86,"night":.34},
	"moonlight":{"at":712.,"word":"Moonlit night","start":"Starts at night","low":.0,"night":.90},
	"bluenight":{"at":712.,"word":"Snowy night","start":"Starts at night","low":.30,"night":.62,"mist":.35,"dawn":1.,"rain":.75,"wind":.7},
	"dawn":{"at":928.,"word":"Pink dawn","start":"Starts at dawn","low":.78,"dawn":1.,"night":.10},
	"sunrise":{"at":0.,"word":"Sunrise","start":"Starts at sunrise","low":.66,"dawn":1.},
	"mist":{"at":70.,"word":"Morning mist","start":"Starts in the morning","low":.26,"dawn":1.,"mist":1.},
	"grey":{"at":110.,"word":"Grey and windy","start":"Starts in the morning","low":.12,"dawn":1.,"rain":.58,"wind":.8}}
# One day and night. Second, low, night, dawn, gold (see HOURS), then how low the sun itself
# stands: in the night its light is gone and it waits below, so it never climbs back.
# The table below is written in 960 steps. They pass in LASTS real seconds, so a match sees
# sunset after some minutes, then night and a new morning.
const ROUND=960.
const LASTS=420.
const PACE=ROUND/LASTS
const DAY=[
	[.0,.66,.0,1.,.0,.66],
	[75.,.24,.0,1.,.0,.24],
	[165.,.0,.0,1.,.0,.0],
	[300.,.0,.0,.0,.0,.0],
	[420.,.35,.0,.0,.12,.35],
	[495.,.52,.0,.0,.75,.52],
	[560.,.80,.0,.0,.0,.80],
	[605.,.86,.20,.0,.0,.86],
	[650.,.42,.74,.0,.0,.88],
	[695.,.0,.90,.0,.0,.88],
	[855.,.0,.90,1.,.0,.84],
	[897.,.42,.60,1.,.0,.84],
	[935.,.78,.10,1.,.0,.78],
	[960.,.66,.0,1.,.0,.66]]
# From this second on the chip says so.
const NAMES=[[.0,"Sunrise"],[35.,"Morning"],[165.,"Midday"],[330.,"Afternoon"],[455.,"Evening"],[525.,"Sunset"],[590.,"Dusk"],[650.,"Night"],[885.,"Dawn"],[945.,"Sunrise"]]
const HOME=Vector2(14.1,13.1)   # the land round a hearth
const YARD=Vector2(10.,12.4)     # level to here, wild from there
const SHORE=66                  # the played land lies within this, further out is scenery
const WIDE_SHORE=94             # on the maps that use more of the planet
const TOP=55
const DEEP=-2.2
# Scenery on the far side, well away from every home.
const BASIN=Vector2(98,0)
const ISLET=Vector2(-86,24)
const VENT=Vector2(-92,-22)

const Plots=preload("res://plots.gd")
const COMPASS=["East","Southeast","South","Southwest","West","Northwest","North","Northeast"]

static func list(size:int)->Array:
	return MAPS.filter(func(m):return m.size==size and !m.get("retired",false)).map(func(m):return {"id":m.id,"name":m.name,"size":m.size,"land":m.look,"large":m.get("large",false),"boats":m.get("boats",false),"hour":HOURS[m.hour].word,"start":HOURS[m.hour].start,"words":words(m)})

# One short line for the room page: "Desert, late afternoon, large".
static func words(m:Dictionary)->String:
	return LANDS[m.look].word+", "+HOURS[m.hour].word.to_lower()+(", islands" if m.get("boats",false) else "")+(", large" if m.get("large",false) else "")

static func find(id:String)->Dictionary:
	for m in MAPS:
		if m.id!=id:continue
		var out:Dictionary=m.duplicate(true)
		for k in ["hill","plain","glade","ridge","river","lake","dam","isle","reef","lava"]:
			if !out.has(k):out[k]=[]
		# "land" is the name of the country for everybody outside this file.
		out.shapes=out.land
		out.land=m.look
		out.large=m.get("large",false)
		out.wide=m.get("wide",out.large and m.turn in ["two","mirror"])
		out.shore=WIDE_SHORE if out.wide else SHORE
		out.country=LANDS[m.look]
		if m.has("trees"):
			out.country=out.country.duplicate()
			out.country.trees=m.trees
		var air={"night":.0,"low":.0,"dawn":.0,"rain":.0,"shower":.0,"mist":.0,"wind":.0,"gold":.0}
		air.merge(HOURS[m.hour],true)
		air.merge(m.get("air",{}),true)
		out.air=air
		for k in ["tint","oaks"]:
			if !out.has(k):out[k]=out.country.get(k,.0)
		var ways:Array=TURNS[m.turn]
		var homes:Array[Vector2]=[]
		var gates:Array[Vector2]=[]
		for o in ways:homes.append(turn(o,Vector2(m.home[0],m.home[1])).snappedf(1./64.))
		for o in ways:
			var p=turn(o,Vector2(m.gate[0],m.gate[1])).snappedf(1./64.)
			if !gates.has(p):gates.append(p)
		if m.has("gate2"):
			for o in ways:
				var p=turn(o,Vector2(m.gate2[0],m.gate2[1])).snappedf(1./64.)
				if !gates.has(p):gates.append(p)
		if m.middle:gates.append(Vector2.ZERO)
		out.homes=homes
		out.gates=gates
		out.gate_names=gates.map(func(p):return "Middle" if p==Vector2.ZERO else COMPASS[posmod(roundi(p.angle()/TAU*8.+.01),8)])
		return out
	return {}

# The check of all map data and of the worlds they make:
# WORLDS is what is really built.
const WORLDS={"twin_valleys":"df742c3852d6c7df","moon_lake":"d133d5716cf1a6f0","long_caravan":"f616258a48a7906e",
	"two_shores":"69200871e3ee5d9a","three_peaks":"b94a5e72fdbcdd7f","fire_mountain":"e827858518aa7bdf",
	"coral_ring":"250485f4642ad0ab","dry_wells":"3310453e10ad2bd8","three_rivers":"aac7fb8812415a74","four_corners":"d4879a63525ddc5e",
	"the_wheel":"3f16e6e234ca0d58","white_pass":"2e103688dd663887","red_river":"0cd8ed1872c39e9f",
	"great_plain":"0577b3687826ef2c","trade_winds":"d96957c22ed40fcc"}
static func digest()->String:
	return (var_to_str(MAPS)+var_to_str(TURNS)+var_to_str(WORLDS)+str(REV)).sha256_text()

# A small picture of the land from above, made from the real map.
static func picture(id:String)->Texture2D:
	var path="res://net/maps/"+id+".res"
	return load(path) if ResourceLoader.exists(path) else null

static func turn(o:Array,p:Vector2)->Vector2:
	return Ground.turn(o,p)

static func back(o:Array,p:Vector2)->Vector2:
	return Ground.back(o,p)

# An offset from a hearth, turned with the land of row.
static func facing(m:Dictionary,row:int,offset:Vector2)->Vector2:
	return turn(TURNS[m.turn][row],offset*m.get("face",1.))

static func unface(m:Dictionary,row:int,offset:Vector2)->Vector2:
	return back(TURNS[m.turn][row],offset)*m.get("face",1.)

# The point of the drawing that p is a copy of, how far the next
# border is, and whose land it is: [point, metres, row].
static func fold(m:Dictionary,p:Vector2)->Array:
	var ways:Array=TURNS[m.turn]
	if m.turn=="mirror":
		var q=Vector2(-absf(p.x),-absf(p.y))
		var row=(1 if p.y<=.0 else 2) if p.x>.0 else (0 if p.y<=.0 else 3)
		return [q,99.,row]
	var half=PI/ways.size()
	var axis=Vector2(m.home[0],m.home[1]).normalized()
	for row in ways.size():
		var q=back(ways[row],p)
		var a=atan2(axis.cross(q),axis.dot(q))
		if (a>-half+.00001 and a<=half+.00001) or row==ways.size()-1:
			return [q,q.length()*sin(clampf(half-absf(a),.0,PI*.5)),row]
	return [p,.0,0]

# The village of every tribe, seen from its hearth: the blue one of the free map. It is
# turned and mirrored like the land, so everybody starts on the same side of the
# hearth, seen from the gate. At the start only the hearth, the timber pile, two lamps
# and two trees stand there. Lodges, towers and fences are places only: the ground there
# is level and kept free of trees, and the ways are measured as if they stood (ways_of),
# so the land under a seed stays what it was.
const PILE=Vector2(-1.97,.91)
const TOWERS=[Vector2(-3.45,-3.),Vector2(3.97,-3.36)]
const OAKS=[Vector2(-5.9,-1.5),Vector2(-4.75,3.95)]
const LAMPS=[Vector2(-.99,.91),Vector2(1.03,.93)]
const LEADER=Vector2(1.95,-1.5)  # for ways_of only, a match starts with NAVIGATOR
# Beside the door. From here the walk to the first gate differs least between the tribes
# (6 percent on 14 maps): from behind the hearth the way around it cost one of them more.
const NAVIGATOR=Vector2(2.17,1.25)
const HANDS=[Vector2(-3.27,1.96),Vector2(-3.27,.92),Vector2(-3.27,-.12),Vector2(-4.2,.92)]  # the first builders
const DOOR=Vector2(.0,1.68)     # new people step out here, muster_flag.gd exit_at()

# A place near the hearth of this row, given as an offset of the blue village.
static func spot(m:Dictionary,row:int,q:Vector2)->Vector2:
	return m.homes[row]+turn(TURNS[m.turn][row],q*m.get("face",1.)).snappedf(1./1024.)

# Places on the chart for the tribe of this row: hearth and its angle, lodges,
# towers, oaks, lamps, pile, leader, door, people (7, by the door), hands and fences
# ([middle, bearing, panels, places of the panels]).
static func village(m:Dictionary,row:int)->Dictionary:
	var at=func(q):return spot(m,row,q)
	var way=func(q):return turn(TURNS[m.turn][row],q*m.get("face",1.)).angle()
	var out={"hearth":m.homes[row],"angle":PI*.5-way.call(Vector2(.0,1.)),"lodges":Plots.LODGES.map(at),"towers":TOWERS.map(at),"oaks":OAKS.map(at),"lamps":LAMPS.map(at),
		"pile":at.call(PILE),"leader":at.call(LEADER),"door":at.call(DOOR),"people":[],"hands":[],"fences":[]}
	for j in 7:out.people.append(at.call(Vector2(2.4+(j%3)*.84,-.38+floorf(j/3.)*.92)))
	out.hands=HANDS.map(at)
	for f in Plots.FENCES:
		var axis=Vector2.from_angle(f[1])
		out.fences.append([at.call(f[0]),way.call(axis),f[2],range(f[2]).map(func(i):return at.call(f[0]+axis*(i-(f[2]-1)*.5)*.944))])
	return out

# ---- the ground ---------------------------------------------------------

class Ground extends RefCounted:
	var X=132     # half metres to each side
	const Y=110
	var PITCH=265
	var m
	var ways
	var noise
	var h=PackedFloat32Array()
	var n1=PackedFloat32Array()
	var n2=PackedFloat32Array()
	var n3=PackedFloat32Array()
	var mine=PackedByteArray()  # cells worked out here, the others are copied
	var exact=false             # do the copies fall on cells?
	var rag=1.
	var rise=1.

	static func turn(o:Array,p:Vector2)->Vector2:
		return Vector2(o[0]*p.x+o[1]*p.y,o[2]*p.x+o[3]*p.y)

	static func back(o:Array,p:Vector2)->Vector2:
		return Vector2(o[0]*p.x+o[2]*p.y,o[1]*p.x+o[3]*p.y)

	func _init(world,map):
		m=map
		noise=world.noise
		ways=TURNS[m.turn]
		exact=m.turn!="three"
		rag=m.get("rag",1.)
		rise=m.get("rise",1.)
		X=roundi(m.shore*2.)
		PITCH=2*X+1
		var size=PITCH*(2*Y+1)
		h.resize(size)
		h.fill(DEEP)
		for list in [n1,n2,n3]:list.resize(size)
		mine.resize(size)
		var share=1./sqrt(float(ways.size()))
		for y in range(-Y,Y+1):
			for x in range(-X,X+1):
				if exact and source(x,y)!=Vector2i(x,y):continue
				var i=(y+Y)*PITCH+x+X
				mine[i]=1
				var p=Vector2(x,y)*.5
				var a=.0
				var b=.0
				var c=.0
				for o in ways:
					var q=turn(o,p)
					a+=noise.get_noise_2d(q.x,q.y)
					b+=noise.get_noise_2d(q.x*3.13,q.y*3.13)
					c+=noise.get_noise_2d(q.x*.39,q.y*.39)
				n1[i]=a*share
				n2[i]=b*share
				n3[i]=c*share

	# The cell this one is a copy of.
	func source(x:int,y:int)->Vector2i:
		var best=Vector2i(x,y)
		for o in ways:
			var c=Vector2i(roundi(o[0]*x+o[1]*y),roundi(o[2]*x+o[3]*y))
			if c.x<best.x or (c.x==best.x and c.y<best.y):best=c
		return best

	# Calls work(cell number, place in the drawing) for all cells near a shape.
	func each(lo:Vector2,hi:Vector2,work:Callable):
		for o in ways:
			var box=Rect2(turn(o,lo),Vector2.ZERO)
			for q in [hi,Vector2(lo.x,hi.y),Vector2(hi.x,lo.y)]:box=box.expand(turn(o,q))
			for y in range(maxi(-Y,floori(box.position.y*2.)),mini(Y,ceili(box.end.y*2.))+1):
				for x in range(maxi(-X,floori(box.position.x*2.)),mini(X,ceili(box.end.x*2.))+1):
					var i=(y+Y)*PITCH+x+X
					if mine[i]:work.call(i,back(o,Vector2(x,y)*.5))

	func land(c:Vector2,axes:Vector2):
		each(c-axes*1.5,c+axes*1.5,func(i,q):
			var local=(q-c)/axes
			var r=local.length()
			if r>1.49:return
			var angle=local.angle()
			var coast=.063*sin(angle*3.+c.x)+.048*sin(5.*angle+c.x*.42)+.026*cos(8.*angle-c.y*.23)
			var top=1.05+n1[i]*.43+n2[i]*.085+.62*maxf(.0,n3[i])
			h[i]=maxf(h[i],minf(((1.+coast*rag-r)*6.38+.96*rag*n1[i]+.193*n2[i])*rise,top)))

	func road(row:Array):
		var a=Vector2(row[0],row[1])
		var b=Vector2(row[2],row[3])
		var width:float=row[4]
		var bend:float=row[5]
		var axis=a.direction_to(b)
		var side=axis.orthogonal()
		var length=a.distance_to(b)
		var pad=Vector2.ONE*(absf(bend)+width+3.)
		each(a.min(b)-pad,a.max(b)+pad,func(i,q):
			var along=(q-a).dot(axis)
			if along<.0 or along>length:return
			var t=along/length
			var band=absf((q-a).dot(side)-bend*sin(PI*t))
			if band>width+3.1:return
			var shore=width+.35*sin(t*TAU*1.6)+.22*cos(t*TAU*2.7)+.9*n1[i]+.18*n2[i]
			if row.size()>7:
				var end=absf(2.*t-1.)
				shore=lerpf(shore,-3.,row[7]*end*end*end)
			var top=1.04+.26*n1[i]+.15*n2[i]+.18*sin(PI*t)
			if row.size()>6:top=row[6]+.05*n2[i]
			h[i]=maxf(h[i],minf(top,(shore-band)*.92)))

	func hill(c:Vector2,radius:float,height:float,flat:float):
		each(c-Vector2.ONE*radius*1.2,c+Vector2.ONE*radius*1.2,func(i,q):
			if h[i]<.23:return
			var off=q-c
			var d=off.length()+.46*n1[i]+.3*sin(off.angle()*4.+c.y)
			var gain=(1.-smoothstep(radius*flat,radius,d))*smoothstep(.23,.94,h[i])
			h[i]+=height*gain*(.96+.12*n1[i]))

	# Open ground. The coast and what lies under water stay as they are.
	func plain(c:Vector2,axes:Vector2):
		each(c-axes,c+axes,func(i,q):
			var open=(1.-smoothstep(.74,1.,((q-c)/axes).length()+.12*n1[i]))*smoothstep(.15,.7,h[i])
			if open>.0:h[i]=lerpf(h[i],1.12+.42*n3[i]+.03*n2[i],open))

	func ridge(row:Array):
		var a=Vector2(row[0],row[1])
		var b=Vector2(row[2],row[3])
		var width:float=row[4]
		var fall:float=row[8] if row.size()>8 else 1.
		var axis=a.direction_to(b)
		var length=a.distance_to(b)
		var pad=Vector2.ONE*(absf(row[6])+width*1.4+1.)
		each(a.min(b)-pad,a.max(b)+pad,func(i,q):
			if h[i]<.23:return
			var along=(q-a).dot(axis)
			var t=clampf(along/length,.0,1.)
			var off=Vector2(along-t*length,(q-a).dot(axis.orthogonal())-row[6]*sin(PI*t))
			var d=off.length()+.8*n1[i]+.4*n2[i]
			h[i]+=row[5]*lerpf(1.,fall,smoothstep(.2,1.,t))*(1.-smoothstep(width*row[7],width,d))*smoothstep(.23,.94,h[i])*(.94+.22*n1[i]))

	func lake(c:Vector2,axes:Vector2,bank:float):
		var far=1.6 if bank==.8 else 1.2+1.5/(bank*minf(axes.x,axes.y))
		each(c-axes*far,c+axes*far,func(i,q):
			var local=(q-c)/axes
			var angle=local.angle()
			var edge=1.+.05*sin(angle*3.+c.x)+.035*sin(angle*5.+c.y)
			h[i]=minf(h[i],maxf(DEEP,(local.length()-edge)*minf(axes.x,axes.y)*bank+.5*n1[i])))

	func river(row:Array):
		var a=Vector2(row[0],row[1])
		var b=Vector2(row[2],row[3])
		var axis=a.direction_to(b)
		var length=a.distance_to(b)
		var pad=Vector2.ONE*(absf(row[5])+row[4]+5.)
		each(a.min(b)-pad,a.max(b)+pad,func(i,q):
			var along=(q-a).dot(axis)
			var over=maxf(-along,along-length)
			if over>.0 and row.size()<7:return
			var t=clampf(along/length,.0,1.)
			var band=absf((q-a).dot(axis.orthogonal())-row[5]*sin(PI*t))
			var width=row[4]+.5*sin(t*TAU*2.3)+.4*cos(t*TAU*3.7)+.7*n1[i]
			if row.size()>6:
				if over>.0:band=Vector2(band,over).length()
				var end=absf(2.*t-1.)
				width*=1.-row[6]*end*end*end
			h[i]=minf(h[i],maxf(-1.5,(band-width)*.85+.2*n2[i])))

	# Only the bed of the sea rises. No coast moves, nobody walks there.
	func reef(row:Array):
		var c=Vector2(row[0],row[1])
		var axes=Vector2(row[2],row[3])
		each(c-axes*1.2,c+axes*1.2,func(i,q):
			var local=(q-c)/axes
			var open=1.-smoothstep(.70,1.,local.length()+.05*sin(local.angle()*5.+c.x)+.16*n1[i])
			if open>.0:h[i]=maxf(h[i],lerpf(DEEP,-row[4]+.20*n3[i]+.05*n2[i],open)))

	func pad(c:Vector2,inner:float,outer:float,level:float):
		each(c-Vector2.ONE*outer,c+Vector2.ONE*outer,func(i,q):
			var d=q.distance_to(c)
			if d<=outer:h[i]=lerpf(level+.021*n2[i],h[i],smoothstep(inner,outer,d)))

	# Sand behind every hearth that runs gently down into deep water: room for a boat yard.
	func beach(home:Vector2):
		var sea=home.normalized()
		var out=home+sea*13.
		each(out-Vector2.ONE*9.,out+Vector2.ONE*9.,func(i,q):
			var along=(q-home).dot(sea)+m.get("beach",.0)
			var across=absf((q-home).dot(sea.orthogonal()))
			var mask=(1.-smoothstep(3.6,6.6,across))*smoothstep(8.2,10.2,along)*(1.-smoothstep(16.,19.,along))
			if mask>.0:h[i]=lerpf(h[i],clampf((13.-along+.3*n1[i])*.72,-2.1,.96+.021*n2[i]),mask))

	# The rock bed of the lava lake is the same as in campaign_planets.gd.
	func fire(lift:float):
		each(-Vector2.ONE*6.5,Vector2.ONE*6.5,func(i,q):
			var d=q.length()+n1[i]*.2
			h[i]=lerpf(2.41+lift+smoothstep(1.48,2.95,d)*1.46+n2[i]*.3,h[i],smoothstep(2.85,6.35,d)))

	func write(world):
		for y in range(-Y,Y+1):
			for x in range(-X,X+1):
				var i=(y+Y)*PITCH+x+X
				if !mine[i]:
					var c=source(x,y)
					i=(c.y+Y)*PITCH+c.x+X
				# Rounded, so that the last bit of a sine is the same on every PC.
				if h[i]>DEEP:world.put(x,y,snappedf(h[i],1./1024.))

# The seed moves what was drawn by hand a little.
static func _moved(rng:RandomNumberGenerator,row:Array,by:float)->Array:
	var out=row.duplicate()
	out[0]+=snappedf(rng.randf_range(-by,by),1./64.)
	out[1]+=snappedf(rng.randf_range(-by,by),1./64.)
	return out

static func build(w):
	var m=w.match_map
	w.heights.fill(Color(DEEP,.0,.0))
	w.nav.fill_solid_region(w.nav.region,true)
	w.routes.reset()
	var home=Vector2(m.home[0],m.home[1])
	var gate=Vector2(m.gate[0],m.gate[1])
	var k=Ground.new(w,m)
	k.land(home,HOME)
	for row in m.shapes:
		var s=_moved(w.rng,row,.0 if row[0]==.0 and row[1]==.0 else .8)
		k.land(Vector2(s[0],s[1]),Vector2(s[2],s[3])*w.rng.randf_range(.96,1.05))
	for row in m.road:k.road(row)
	for row in m.hill:
		var s=_moved(w.rng,row,1.1)
		k.hill(Vector2(s[0],s[1]),s[2],s[3]*w.rng.randf_range(.85,1.15),row[4] if row.size()>4 else .0)
	for row in m.plain:k.plain(Vector2(row[0],row[1]),Vector2(row[2],row[3]))
	for row in m.ridge:k.ridge(row)
	for row in m.river:k.river(row)
	for row in m.lake:k.lake(Vector2(row[0],row[1]),Vector2(row[2],row[3])*w.rng.randf_range(.97,1.03),row[4] if row.size()>4 else .8)
	for row in m.lava:k.river(row)
	for row in m.isle:k.land(Vector2(row[0],row[1]),Vector2(row[2],row[3]))
	for row in m.dam:k.road(row)
	for row in m.reef:k.reef(row)
	if m.get("fire",false):k.fire(m.get("lift",.0))
	var yard:Array=m.get("yard",[YARD.x,YARD.y])
	k.pad(home,yard[0],yard[1],1.02)
	k.beach(home)
	k.pad(gate,4.2,5.9,1.08)
	if m.has("gate2"):k.pad(Vector2(m.gate2[0],m.gate2[1]),4.2,5.9,1.08)
	if m.middle:k.pad(Vector2.ZERO,4.2,m.get("skirt",5.9),m.get("high",1.12))
	k.write(w)
	_molten(w)
	_scenery(w)

# The lava streams of all tribes as [from, to, half width, bend], and the cells they fill.
static func streams(m:Dictionary)->Array:
	var out=[]
	for row in m.get("lava",[]):
		for o in TURNS[m.turn]:
			# A mirrored stream bends to the other side.
			out.append([turn(o,Vector2(row[0],row[1])),turn(o,Vector2(row[2],row[3])),row[4],row[5]*signf(o[0]*o[3]-o[1]*o[2])])
	return out

static func _molten(w):
	w.lava.clear()
	for s in streams(w.match_map):
		var grow=Vector2.ONE*(s[2]+absf(s[3])+3.)
		var lo=Vector2i(((s[0].min(s[1])-grow)*2.).floor())
		var hi=Vector2i(((s[0].max(s[1])+grow)*2.).ceil())
		for y in range(lo.y,hi.y+1):
			for x in range(lo.x,hi.x+1):
				if w.raw(x,y)<.2:w.lava.append(Vector2i(x,y))

# Small islands far outside the played land, the old ferry's island and, where
# it is not the middle of the map, the fire mountain. Nothing there helps anybody.
static func _scenery(w):
	var Old=w.Maps
	Old._shelf(w,w.ISLET,Vector2(8.35,7.15))
	if !w.match_map.get("fire",false):
		Old._shelf(w,w.VENT,Vector2(9.,8.4))
		Old._volcano(w)
	# A wide map leaves no room for the island of the oracle, closed in every shared match.
	if !w.match_map.wide:w._far_side()
	Old._pad(w,w.ISLET,4.35,6.11,1.02)
	for i in (14 if w.match_map.wide else 26):
		var p=Vector2(w.rng.randf_range(w.match_map.shore+9.,126.)*(1. if i%2 else -1.),w.rng.randf_range(-46.,46.))
		var axes=Vector2(w.rng.randf_range(3.,8.),w.rng.randf_range(3.,7.))
		if p.distance_to(w.ISLET)<19. or p.distance_to(w.VENT)<17. or (!w.match_map.wide and p.distance_to(w.BASIN)<33.):continue
		if absf(p.x)+axes.x*1.5>126.:continue
		Old._shelf(w,p,axes)

# Can everybody walk to every gate and to every other home, is it the same way for
# all, and are there two ways into every village? The seed moves hills a little;
# a map that fails gets the next seed.
const EVEN=.07          # best and worst way
const HOLD=3.95         # so near to a gate counts, main.gd
static func valid(w)->bool:
	for p in w.homes+w.GATES:
		if !w.passable(p):return false
	var rows=ways_of(w)
	for r in rows:
		if r.values().any(func(v):return !is_finite(v)) or r.open<2:return false
	for k in ["gate","first","middle","next"]:
		var v=rows.map(func(r):return r[k])
		if v.max()*(1.-EVEN)>v.min():return false
	return !w.match_map.get("boats",false) or one_sea(w)

# On a map of islands every boat can go everywhere. A sandbar or a cape that grew a
# little too far at some seed would cut the sea in two, and nobody could sail to the
# gates on the other side. Open water as boats know it (waters.gd rebuild); ponds and
# small coves do not count.
const COVE=600          # quarter square metres
static func one_sea(w)->bool:
	var sea=load("res://waters.gd")
	var box:Rect2i=sea.DOMAIN
	var land:PackedFloat32Array=w.heights.get_data().to_float32_array()
	var wide:int=box.size.x
	var count:int=box.get_area()
	var shut=PackedByteArray()
	shut.resize(count)
	var hull=PackedInt32Array()
	for o in sea.INSET:hull.append(o.x+o.y*wide)
	for y in box.size.y:
		var from:int=(box.position.y+y+128)*w.W+box.position.x+256
		for x in wide:
			var i:int=y*wide+x
			if x<2 or y<2 or x>=wide-2 or y>=box.size.y-2:shut[i]=1
			elif land[from+x]>-.155:
				for d in hull:
					if i+d>=0 and i+d<count:shut[i+d]=1
	var seas=0
	for i in count:
		if shut[i]:continue
		shut[i]=1
		var todo=PackedInt32Array([i])
		var at=0
		while at<todo.size():
			var c=todo[at]
			at+=1
			for d in [1,-1,wide,-wide]:
				if !shut[c+d]:
					shut[c+d]=1
					todo.append(c+d)
		if at>COVE:seas+=1
	return seas==1

# For every home, in metres: from the door to the nearest gate, the same for the first
# people, to the middle, to the next home, and the number of ways in. Measured as in
# the match: hearths, lodges, towers and gates stand, and steep ground costs more.
static func ways_of(w)->Array:
	var m=w.match_map
	var boats=m.get("boats",false)
	var kept:Array=w.occupied.duplicate()
	# The rock ledges come later (globe.gd decorate) and change what is steep.
	var bare=[w.heights.get_data(),w._samples] if w.props.is_empty() else []
	if !bare.is_empty():
		w._samples=w._rock_shelves()
		w.heights.set_data(w.W,w.H,false,Image.FORMAT_RF,w._samples.to_byte_array())
	var weights=preload("res://terrain_weights.gd").new(w)
	var towns=range(w.homes.size()).map(func(i):return village(m,i))
	for p in w.GATES:w.occupied.append([p,1.47*.91])
	for t in towns:
		w.occupied.append([t.hearth,1.41*.91])
		w.occupied.append([t.pile,.51])
		for p in t.lodges:w.occupied.append([p,1.045*.91])
		for p in t.towers:w.occupied.append([p,.47])
	w.lock_sites()
	var out=[]
	for i in towns.size():
		var t=towns[i]
		var r={"gate":INF,"first":INF,"middle":INF,"next":INF,"open":.0}
		var cut=false
		var dry=0
		for gate in w.GATES:
			var d=reach(w,t.door,gate,HOLD)
			if d==INF:
				cut=!boats
				continue
			dry+=1
			r.gate=minf(r.gate,d)
			var sum=.0
			for p in [t.leader]+t.people:sum+=reach(w,p,gate,HOLD)
			r.first=minf(r.first,sum/8.)
		if m.get("fire",false):
			# The crater itself is closed: up to its foot.
			for k in 24:
				var p=Vector2.from_angle(k*TAU/24.)*8.
				if w.passable(p):r.middle=minf(r.middle,reach(w,t.door,p,.6))
		else:r.middle=reach(w,t.door,Vector2.ZERO,HOLD)
		for p in w.homes:
			if p!=w.homes[i]:r.next=minf(r.next,reach(w,t.door,p,3.))
		if boats:
			# Islands: nobody walks to another tribe or to the middle.
			r.middle=NAN if is_finite(r.middle) else 1.
			r.next=NAN if is_finite(r.next) else 1.
			# Nor to any gate but his own: a dry way for one tribe alone would be a gift.
			if dry>1:cut=true
		r.open=float(_openings(w,w.homes[i],w.GATES[i] if boats else w.GATES[-1]))
		if cut:r.gate=INF
		out.append(r)
	# Leave the ground and the walking grid as they were.
	if !bare.is_empty():
		w.heights.set_data(w.W,w.H,false,Image.FORMAT_RF,bare[0])
		w._samples=bare[1]
	for pair in w.occupied.slice(kept.size()):
		var c=Vector2i((pair[0]*2.).round())
		for y in range(c.y-4,c.y+5):
			for x in range(c.x-4,c.x+5):_free(w,Vector2i(x,y))
	w.occupied.resize(kept.size())
	w.lock_sites()
	w.changed_land.disconnect(weights.paint)
	if w.foot_cost==null:w.nav.fill_weight_scale_region(w.nav.region,1.)
	return out

static func _free(w,cell:Vector2i):
	var shut:bool=w.raw(cell.x,cell.y)<.13
	w.nav.set_point_solid(cell,shut)
	w.routes.stamp(cell.x,cell.y,shut)

# Metres on foot until so near to the goal.
static func reach(w,from:Vector2,goal:Vector2,near:float)->float:
	var path=w.path(from,goal)
	if path.is_empty():return INF
	var sum=.0
	for p in path:
		var n=ceili(from.distance_to(p)/.1)
		for i in range(1,n+1):
			var q=from.lerp(p,float(i)/n)
			if q.distance_to(goal)<=near:return sum+from.distance_to(q)
		sum+=from.distance_to(p)
		from=p
	return sum

# On open ground and on an island there are no single ways: a wide front counts as several.
static func broad(w,degrees:int)->int:
	return 1 if w.match_map.plain.is_empty() and !w.match_map.get("boats",false) else 1+degrees/50

# How far out on an open plain or a glade: 0 at its rim and beyond, 1 well inside.
static func open_ground(m:Dictionary,q:Vector2)->float:
	var out=.0
	for row in m.plain+m.glade:
		var r=((q-Vector2(row[0],row[1]))/Vector2(row[2],row[3])).length()
		out=maxf(out,1.-smoothstep(.80,.98,r))
	return out

# Dry gaps in a ring round the village from where one gets to the goal without
# crossing the village.
static func _openings(w,home:Vector2,goal:Vector2)->int:
	const RING=15.
	var middle=Vector2i((home*2.).round())
	var shut=[]
	for y in range(-30,31):
		for x in range(-30,31):
			var c=middle+Vector2i(x,y)
			if Vector2(c).distance_to(home*2.)<RING*2. and !w.nav.is_point_solid(c):
				w.nav.set_point_solid(c,true)
				shut.append(c)
	var cells=[]
	for i in 360:cells.append(Vector2i(((home+Vector2.from_angle(i*TAU/360.)*(RING+.8))*2.).round()))
	var open=cells.map(func(c):return !w.nav.is_point_solid(c))
	var end=Vector2i((w.nearest(goal)*2.).round())
	var ways=0
	var i0=open.find(false)
	if i0<0 and !w.match_map.plain.is_empty():return 4
	var run=0
	for i in (361 if i0>=0 else 0):
		if i<360 and open[(i0+i)%360]:
			run+=1
			continue
		# A yard and a half wide at least.
		if run>=6 and !w.nav.get_id_path(cells[(i0+i-1-run/2)%360],end).is_empty():ways+=broad(w,run)
		run=0
	for c in shut:w.nav.set_point_solid(c,false)
	return ways

# ---- what grows there ---------------------------------------------------

# Where a tree may stand, and all its copies with it: the crown clear of the ring
# round the hearth where a tribe puts its first hall, the foot a step from the
# water and on no slope steeper than 35 degrees. land: the ground with its rock ledges.
const FIRST=7.6         # from the hearth to the far wall of that hall
const SHORELINE=.13     # lower ground is water for everybody on foot
const STEEP=.7          # metres up for every metre, about as for the bushes (groves.gd)
static func rooted(w,land,ways:Array,p:Vector2,crown0:float)->bool:
	for o in ways:
		var at=turn(o,p)
		if w.homes.any(func(home):return at.distance_to(home)<FIRST+crown0):return false
		if !firm_foot(land,at):return false
	return true

# No stone hangs on the wall of a ridge.
static func hangs(m:Dictionary,land,ways:Array,p:Vector2)->bool:
	return !m.ridge.is_empty() and ways.any(func(o):return slope(land,turn(o,p))>STEEP)

static func slope(land,at:Vector2)->float:
	var x=Vector2(Plots.wide(land,at).x*.5,.0)
	var y=Vector2(.0,.5)
	return Vector2(land.altitude(at+x)-land.altitude(at-x),land.altitude(at+y)-land.altitude(at-y)).length()

static func firm_foot(land,at:Vector2)->bool:
	var m=Plots.wide(land,at)
	for i in 16:
		if land.altitude(at+Vector2.from_angle(i*TAU/16.)*m)<SHORELINE:return false
	return slope(land,at)<=STEEP

# Trees, stones and bushes, laid out once and repeated for every tribe.
static func plant(w):
	var ledges=Plots.Land.new(w)
	ledges.samples=w._rock_shelves()
	var m=w.match_map
	var ways:Array=TURNS[m.turn]
	var home=Vector2(m.home[0],m.home[1])
	var rng:RandomNumberGenerator=w.rng
	var grown=w.Looks.on("groves")
	var land:Dictionary=m.country
	var shore:float=m.shore
	var room=shore/SHORE   # a wider map has more ground to plant
	var tries=roundi(6400.*land.wood*m.get("wood",1.)*room/ways.size())
	var full={}
	var big=[]
	var thick=[]
	for c in m.get("copse",[]):
		for i in (int(c[3]) if c.size()>3 else 0):thick.append(c)
	for i in tries+thick.size():
		var p=Vector2(rng.randf_range(-shore,shore),rng.randf_range(-TOP,TOP))
		if i>=tries:
			var c=thick[i-tries]
			p=Vector2(c[0],c[1])+Vector2.from_angle(p.x/shore*PI)*c[2]*sqrt(absf(p.y)/TOP)
		var dice=[rng.randf(),rng.randf(),rng.randf_range(.5,1.2),rng.randf_range(.28,.65),rng.randf()]
		var place=fold(m,p)
		p=Vector2(place[0]).snappedf(1./64.)
		if place[1]<.55:continue
		var at=turn(ways[0],p) # the first copy, on the real map
		var h=w.altitude(at)
		if h<.42:continue
		var d=p.distance_to(home)
		if d<6.6:continue
		# Whoever stands on a plain sees far: trees keep to its rim.
		if !(m.plain.is_empty() and m.glade.is_empty()) and !m.get("copse",[]).any(func(c):return p.distance_to(Vector2(c[0],c[1]))<c[2]) and fposmod(dice[1]*97.,1.)<open_ground(m,p)*(1.-m.get("grove",.05)):continue
		if d<8. and dice[0]<.6:continue
		var clear=false
		for gate in w.GATES:
			var e=at.distance_to(gate)
			if e<3.7 or (e<5.4 and dice[0]<.35):clear=true
		if clear or at.distance_to(w.VENT)<3.7:continue
		var cell=Vector2i((p/1.35).floor())
		if full.has(cell):continue
		var rock=h>2.05 or dice[1]<land.rocks
		var size=dice[2] if !rock else dice[3]*(1.85 if h>1.6 else 1.)*.68
		var kind=w.stones
		if rock and h>3.1 and dice[4]<.085:kind=w.rocks
		elif !rock:
			kind=w.oak if (w.Groves.broad(w,at,h,m.oaks) if grown else sin(p.x*3.1+p.y*.8)>m.oaks) else w.trees
			if i>=tries:kind=w.trees
			if !rooted(w,ledges,ways,p,size*(1. if kind==w.oak else .72)):continue
		if rock and hangs(m,ledges,ways,p):continue
		full[cell]=true
		big.append([p,size,kind])
	for item in big:_repeat(w,ways,item[0],item[1],item[2],false)
	for item in big:
		if rng.randf()>.72:continue
		for j in rng.randi_range(1,3):
			var p=item[0]+Vector2.from_angle(rng.randf_range(.0,TAU))*rng.randf_range(.43,1.32)
			var size=rng.randf_range(.18,.48)
			var kind=w.fern if rng.randf()<land.flowers else w.stones
			var at=turn(ways[0],p)
			if w.altitude(at)<.28 or p.distance_to(home)<5.4 or hangs(m,ledges,ways,p):continue
			if w.GATES.any(func(gate):return at.distance_to(gate)<3.1):continue
			_repeat(w,ways,p,size,kind,true)
	for i in roundi(3400.*room/ways.size()):
		var p=fold(m,Vector2(rng.randf_range(-shore,shore),rng.randf_range(-TOP,TOP)))[0]
		var sizes=[]
		for j in 5:sizes.append(rng.randf_range(.27,.75))
		if absf(w.altitude(turn(ways[0],p))-.18)>.43 or w.noise.get_noise_2d(p.x*.64,p.y*.64)<.11:continue
		for j in 5:
			var q=p+Vector2.from_angle(2.4*j)*(.23*j)
			if absf(w.altitude(turn(ways[0],q))-.14)<.46:_repeat(w,ways,q,sizes[j],w.stones,true)
	# A few on the islands far out.
	for i in 900:
		var p=Vector2(rng.randf_range(shore+3.,125.)*(1. if i%2 else -1.),rng.randf_range(-50.,50.))
		var size=rng.randf_range(.5,1.1)
		if w.altitude(p)<.5 or w.altitude(p)>2. or p.distance_to(w.ISLET)<8. or p.distance_to(w.VENT)<4.:continue
		if i%3 and !firm_foot(ledges,p):continue
		w.add_prop(p,size,(w.trees if land.get("trees","leafy")=="leafy" and m.look!="volcano" else w.oak) if i%3 else w.stones,false)

static func _repeat(w,ways:Array,p:Vector2,size:float,kind,small:bool):
	p=p.snappedf(1./1024.)
	for o in ways:w.add_prop(turn(o,p),size,kind,small)

# ---- how it looks -------------------------------------------------------

# Which crown a broad tree wears: "" broad, "fir". For groves and globe.gd.
static func crown(w,p:Vector2)->String:
	match w.match_map.country.get("trees",""):
		"fir":return "fir"
		"mixed":return "fir" if w.noise.get_noise_2d(p.x*.5-60.,p.y*.5+200.)+.35*smoothstep(1.2,2.4,w.altitude(p))>(.16 if w.match_map.look=="autumn" else -.02) else ""
	return ""

# The stone of the cliffs (ground_look.gdshaderinc), for the boulders on the peaks.
# In the ash everything is dark already.
static func peak_stone(m:Dictionary)->Vector4:
	var d:Array=m.country.dress
	var c=Vector3(.190,.152,.116).lerp(Vector3(.400,.214,.116),.8*d[0])
	return Vector4(c.x,c.y,c.z,clampf(1.-d[1]*1.2,.0,1.))

# Once the ground and the plants have their paint.
static func dress(w):
	var land:Dictionary=w.match_map.country
	var d:Array=land.dress
	w.sea_mat.set_shader_parameter("land_dress",Vector4(d[0],d[1],d[2],d[3]))
	var roads:bool=w.match_map.has("trails")
	w.sea_mat.set_shader_parameter("old_roads",roads)
	if roads:w.sea_mat.set_shader_parameter("old_road",preload("res://net/old_roads.gd").picture(w.match_map,TURNS[w.match_map.turn],w.R))
	for id in w.plant_mats:w.plant_mats[id].set_shader_parameter("turning",land.get("turning",.0))
	for art in [w.stones,w.rocks]:
		if w.plant_mats.has(art.resource_path):w.plant_mats[art.resource_path].set_shader_parameter("peak_stone",peak_stone(w.match_map))

# One number of DAY at a second of the round, without a corner anywhere (monotone cubic).
static func curve(second:float,k:int)->float:
	var i=0
	while i<DAY.size()-2 and DAY[i+1][0]<=second:i+=1
	var slope=func(j:int)->float:
		j=posmod(j,DAY.size()-1)
		return (DAY[j+1][k]-DAY[j][k])/(DAY[j+1][0]-DAY[j][0])
	var bend=func(a:float,b:float)->float:return .0 if a*b<=.0 else 2.*a*b/(a+b)
	var mid=slope.call(i)
	var span=DAY[i+1][0]-DAY[i][0]
	var x=(second-DAY[i][0])/span
	var a=bend.call(slope.call(i-1),mid)*span
	var b=bend.call(mid,slope.call(i+1))*span
	var d=DAY[i+1][k]-DAY[i][k]
	return DAY[i][k]+x*(a+x*(3.*d-2.*a-b+x*(a+b-2.*d)))

# Seconds since the first hour of the map, up to half a round before or after.
static func since(t:float)->float:return wrapf(t*PACE,-ROUND*.5,ROUND*.5)
# The second of the round at the time t of a match. Around the first hour the clock goes
# slowly and catches up later; the night is never stretched.
static func clock(m:Dictionary,t:float)->float:
	var u=since(t)
	var held=.0 if m.air.night>=.5 else 60.
	held*=1.-smoothstep(300.,470.,absf(u))
	return fposmod(m.air.at+u-held*u/140.*exp(.5-u*u/39200.),ROUND)

# The light of a map at the time t of a match, in seconds: a pure function of the tick, the
# same on every PC. It keeps the names of HOURS, and adds
# rise   the height of the sun, later of the moon, as climate.gd wants it
# shade  how strong the light from there and its shadows are. Between sun and moon there are none
# moon   1 when it is the moon
static func day(m:Dictionary,t:float)->Dictionary:
	var a:Dictionary=m.air
	var c=clock(m,t)
	var near=1.-smoothstep(40.,190.,absf(since(t)))
	var out=a.duplicate()
	var k=1
	for id in ["low","night","dawn","gold"]:
		out[id]=clampf(curve(c,k)+(a[id]-curve(a.at,k))*near,.0,1.)
		k+=1
	var high=clampf((a.low-curve(a.at,1))*near,.0,1.)
	out.moon=smoothstep(640.,668.,c)*(1.-smoothstep(884.,908.,c))
	out.rise=.758-.626*lerpf(clampf(curve(c,5)+(a.low-curve(a.at,5))*near,.0,1.),high,out.moon)+.16*lerpf(a.night*near,out.night,out.moon)
	out.shade=1.-smoothstep(600.,640.,c)*(1.-smoothstep(668.,708.,c))-smoothstep(852.,886.,c)*(1.-smoothstep(908.,927.,c))
	return out

# The hour in words, for the chip at the top right.
static func hour_word(m:Dictionary,t:float)->String:
	var at=func(c):
		var k=0
		for i in NAMES.size():
			if c>=NAMES[i][0]:k=i
		return k
	var k=at.call(clock(m,t))
	if k==at.call(m.air.at) and absf(since(t))<ROUND*.25:return m.air.word
	return NAMES[k][1]

# The air of a map: night, drought, snow, rain, low sun, eruption, spring. The country
# gives the season, the time of the match the light.
static func sky(m:Dictionary,t:float,now={})->Array:
	var a:Dictionary=day(m,t) if now.is_empty() else now
	var year:Array=m.country.season
	# A shower passes every four minutes, the first after a minute and a half. Over the dry
	# lands it is a light one, in the lands of snow it snows instead.
	var cycle=fposmod(t+150.,240.)
	var shower=maxf(a.shower,lerpf(.72,.42,year[1]))*smoothstep(.0,12.,cycle)*(1.-smoothstep(46.,62.,cycle))
	var fire=.0
	if m.look=="volcano":
		cycle=fposmod(t,144.)
		fire=maxf(.52,smoothstep(47.,55.,cycle)*(1.-smoothstep(68.,75.,cycle)))
	return [a.night,year[0],year[1],maxf(a.rain,shower)*(1.-year[0]),a.low,fire,year[2]]
# What a rule may know about the weather of these maps: nothing, on all of them the same.
const LAW=[.0,.0,.0,.0,.0,.0,.0]
