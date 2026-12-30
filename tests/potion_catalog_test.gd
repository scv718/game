extends SceneTree
const B = preload("res://scripts/potion_reactions.gd")
var total := 0
var failures := 0
var b
var u
var e
func _initialize():
	run.call_deferred()
func check(ok, description):
	total += 1
	if not ok:failures+=1
	print("PASS " if ok else "FAIL ",description)
func fixture(id, more=[]):
	b=DungeonPanelBattle.new()
	b.setup([{"merc_id":"actor","name":"actor","dmg":10,"interval":1.0,"front":true,"ranged":false,"spellcaster":true,"hp":100,"max_hp":100,"potions":[id]+more}], [{"name":"elite","dmg":10,"interval":1.0,"hp":400,"elite":true}],77)
	u=b.party[0]
	e=b.enemies[0]
func run():
	var res=load("res://scripts/village_resources.gd").new()
	var craft=PotionCraftService.new(res)
	check(PotionData.get_all_ids().size()==25 and PotionData.MARKET_HERBS.size()==4 and PotionData.HERBS.size()==17,"catalog")
	for id in PotionData.get_all_ids():
		var icons=load("res://scripts/item_icons.gd")
		check(icons.texture_for(id)!=null and icons.texture_for("potion:"+id)!=null,"icons "+id)
		for alt in [false,true]:
			var recipe=PotionData.alternate(id) if alt else PotionData.get_definition(id).ingredients
			if recipe.is_empty():continue
			for key in recipe:res.add(key,recipe[key])
			var before=craft.get_stock(id)
			check(craft.craft(id,alt).ok and craft.get_stock(id)==before+1 and not craft.craft(id,alt).ok,"single transaction "+id+" alt="+str(alt))
	for id in ["strength_draught","iron_skin_tonic"]:
		check(res.get_amount("unsellable:"+id)==1 and res.spend("potion:"+id,1) and res.get_amount("unsellable:"+id)==0 and craft.get_stock(id)==1,"alternate consumed first "+id)
	var costs={"strength_draught":2}
	res.add("unsellable:strength_draught",1)
	var regular=craft.packed_regular(res,costs)
	var back={}
	craft.add_returns(back,["strength_draught","strength_draught"],regular)
	check(back=={"potion:strength_draught":2,"unsellable:strength_draught":1},"returned alternate not sellable")
	back.clear()
	craft.add_returns(back,["strength_draught"],regular)
	check(back=={"potion:strength_draught":1},"used alternate first")
	var market=VillageEconomy.new(res)
	check(market.set_trade_prices(load("res://scripts/village_services_3d.gd").DEFAULT_TRADE_PRICES),"quotes")
	res.add("gold",30)
	for herb in PotionData.MARKET_HERBS:check(market.buy_resource(herb,herb,1).ok,herb)
	check(not market.buy_resource("fifth","herb_honeywort",1).ok and res.get_amount("gold")==14,"four shared herb limit")
	check(craft.shadeleaf_debit(true,0).is_empty() and craft.shadeleaf_debit(false,0.2).is_empty() and craft.shadeleaf_debit(true,0.2)=={"potion:shadeleaf_draught":1},"only positive segment")
	var m=MercenaryData.new("p","p",MercenaryData.MercClass.WARRIOR)
	check(not m.equip_potion("shadeleaf_draught",1) and not m.equip_potion("focus_draught",1),"restrictions")
	res.free()
	for id in ["healing_potion","greater_healing_potion"]:
		fixture(id,["healing_potion"])
		u.hp=30
		B.inflict(u,"heal_block",3,1,b)
		b._try_heal_potion(u)
		check(b.potions_used==0,"no healing no spend")
		B.clear(Runes3D.Combat.state(u),"heal_block")
		b._try_heal_potion(u)
		check(u.hp==(60 if id=="healing_potion" else 80) and u.potions.size()==1,"heal "+id)
		u.hp=1
		b._try_heal_potion(u)
		check(u.hp==1 and b.potions_used==1,"node latch")
	for key in B.CURES:
		fixture(B.CURES[key])
		B.inflict(u,key,3,1,b)
		check(b.potions_used==1 and not u.rune_state.has(key),"cure "+key)
		B.inflict(u,key,3,1,b)
		check(u.rune_state.has(key),"reapply "+key)
	for key in ["fear","petrified"]:
		fixture("composure_potion" if key=="fear" else "petrification_relief_potion")
		check(B.inflict(u,key,4,1,b)==2.0 and u.potions.is_empty(),"pre "+key)
	fixture("thaw_potion")
	B.inflict(u,"stun",2,1,b)
	B.inflict(u,"slow",3,1,b)
	check(not u.drank,"ordinary stun and slow")
	Runes3D.Combat.hold(u,"ice",3,b)
	check(u.drank and u.rune_state.has("stun") and not u.rune_state.has("ice"),"only ice exception")
	fixture("quench_potion")
	e.special={"name":"Eye","cooldown":2,"power":1.0,"burn":[0.25,3.0]}
	e.charge=[u]
	b._release_special(e)
	check(u.hp==90 and u.burn_left==0 and u.drank,"initial hit retained and burn removed")
	fixture("antidote_potion")
	B.inflict(u,"stun",1,1,b)
	B.inflict(u,"poison",3,1,b)
	check(not u.drank,"stunned deferral")
	b._tick(u,1.01)
	check(u.drank and not u.rune_state.has("poison"),"retry")
	fixture("strength_draught",["iron_skin_tonic"])
	check(u.rune_dmg==10 and is_equal_approx(b._direct_attack(u),12.0) and u.potions==["iron_skin_tonic"],"start buff separate rune damage")
	fixture("iron_skin_tonic")
	b._strike(e,u)
	check(u.hp==92,"armor")
	fixture("frenzy_draught")
	b._strike(u,e)
	b._strike(e,u)
	check(u.hp==88 and u.rune_state.has("brew_frenzy"),"frenzy")
	fixture("focus_draught")
	check(B.outgoing(u,e,100,false,b)==100 and B.outgoing(u,e,100,true,b)==125 and B.outgoing(u,e,100,true,b)==100,"first spell")
	fixture("focus_draught")
	u.meal_effects={"attack":0.10}
	check(B.outgoing(u,e,110,true,b)==125,"focus replaces meal")
	fixture("hunters_essence")
	b._strike(u,e)
	check(e.hp==390 and e.rune_state.hunter==3,"mark excludes initial")
	for i in 4:b._strike(u,e)
	check(e.hp==347 and not e.rune_state.has("hunter"),"three followups only")
	fixture("ward_tonic")
	u.rune_state={"shell":25}
	b._damage(e,u,20)
	check(not u.drank and u.hp==100,"larger shield wins")
	b._damage(e,u,20)
	check(u.drank and u.hp==100,"shield replaces smaller")
	fixture("ward_tonic")
	u.meal_effects={"guard":0.04}
	b._damage(e,u,20)
	check(u.hp==100 and u.drank and u.rune_state.shell==1,"ward uses raw twenty before wheat")
	fixture("iron_skin_tonic")
	u.meal_effects={"guard":0.1}
	b._damage(e,u,100)
	check(u.hp==20,"armor does not multiply meal")
	fixture("vigor_tonic")
	b._strike(e,u)
	check(not u.drank,"no fatigue no drink")
	u.fatigue=0.6
	u.meal_effects={"fatigue":0.3}
	b._strike(e,u)
	u.cd=4.0
	b._tick(u,1.0)
	check(u.drank and is_equal_approx(u.cd,3.2),"vigor and apple")
	Runes3D.Combat.tick(u,11.1,b)
	b._tick(u,1.0)
	check(is_equal_approx(u.cd,2.48),"apple only after 12 seconds")
	fixture("stonehide_tonic")
	for i in 7:b._damage(e,u,4)
	check(u.hp==84 and b.potions_used==1,"six reductions")
	for sample in [["bronze_sap_tonic","projectile",70],["blackglass_tonic","spell",60],["mistleaf_tonic","area",70]]:
		fixture(sample[0])
		var tag={sample[1]:true}
		u.meal_effects={"guard":0.5}
		check(B.incoming(u,100,tag,b)==50 and not u.drank,"stronger meal "+sample[0])
		u.meal_effects={}
		check(B.incoming(u,100,{"direct":false},b)==100 and not u.drank,"no DOT "+sample[0])
		check(B.incoming(u,100,tag,b)==sample[2] and u.drank,"tag "+sample[0])
		if sample[1]=="projectile":
			for i in 2:check(B.incoming(u,100,tag,b)==70,"bronze")
		check(B.incoming(u,100,tag,b)==100,"expired "+sample[0])
	fixture("stonehide_tonic")
	u.rune_state={"brew_bronze":3, "brew_stone":6}
	check(B.incoming(u,12,{"projectile":true},b)==8 and u.rune_state.brew_bronze==2 and u.rune_state.brew_stone==6,"12 projectile only bronze wins")
	check(B.incoming(u,5,{"projectile":true},b)==3 and u.rune_state.brew_bronze==2 and u.rune_state.brew_stone==5,"5 projectile only stone wins")
	u.meal_effects={"guard":0.5}
	check(B.incoming(u,12,{"projectile":true},b)==6 and u.rune_state.brew_bronze==2 and u.rune_state.brew_stone==5,"food saves both counters")
	fixture("stonehide_tonic")
	u.rune_state={"brew_bronze":2}
	check(B.incoming(u,12,{"projectile":true},b)==8 and not u.drank,"losing bottle stays packed")
	fixture("ward_tonic")
	Runes3D.Combat.hold(u,"down",1,b)
	b._damage(e,u,25)
	check(not u.drank and u.hp==75,"knockdown blocks reactive drink")
	Runes3D.Combat.tick(u,1.1,b)
	b._damage(e,u,25)
	check(u.drank and u.hp==70,"reactive drink after knockdown")
	fixture("sandroot_tonic")
	check(B.displace(u,0,b)==0 and B.displace(u,-4,b)==-2 and B.displace(u,4,b)==4,"distance")
	print("CATALOG ",total-failures,"/",total)
	quit(int(failures>0))
