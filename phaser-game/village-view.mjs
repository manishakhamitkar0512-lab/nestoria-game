import * as Village from './village.mjs';
import { CHAINS, DAY, GENERATORS, MAX_ENERGY } from './estate.mjs';

export function connectVillage({state,sheet,control,element,image,actions,update,sound,showMenu,art,textureName}) {
  const data = Village.village(state);
  const wrap = (items,className) => {
    const container = element('div','',className);
    container.append(...items);
    return container;
  };
  const label = text => element('p',text);
  const icons = {Coins:'sprite_5_2', Gems:'sprite_5_3', Energy:'sprite_5_4'};
  const picture = (type,alt = '') => image(art((icons[type] ?? 'pack_art') + '.png'),alt);
  const tile = (text,img,action,config) => {
    const node = action ? control(text,action,config) : element('div',text);
    node.classList.add('village-tile');
    node.prepend(img);
    return node;
  };
  function reward() { sound('reward'); update(); }
  function progress(value,max,text) {
    const line = document.createElement('progress');
    line.value = value;
    line.max = max;
    line.setAttribute('aria-label',text);
    return line;
  }
  function profile() {
    const name = document.createElement('input');
    name.value = data.profile.name;
    name.maxLength = 22;
    name.setAttribute('aria-label','Player name');
    let {avatar,frame} = data.profile;
    const previews = [0,1,2].map(i => tile(['Mira','Finn','Harbour baker'][i], image(art('customer_' + i + '.png')),() => {
      avatar=i;
      previews.forEach((button,index) => button.setAttribute('aria-pressed',String(index===avatar)));
    }));
    previews.forEach((button,index) => button.setAttribute('aria-pressed',String(index===avatar)));
    const frames = ['Brass','Sea glass','Rose'].map(palette => control(palette,() => {
      frame=palette;
      frames.forEach((button,index) => button.setAttribute('aria-pressed',String(index===['Brass','Sea glass','Rose'].indexOf(frame))));
    }));
    frames[['Brass','Sea glass','Rose'].indexOf(frame)]?.setAttribute('aria-pressed','true');
    sheet('Player profile',[name,wrap(previews,'village-grid'),actions(frames),
      control('Save profile',() => {
        data.profile = {name:name.value.trim() || 'Mira',avatar,frame};
        update(); showMenu();
      },{gold:true})]);
  }
  function energy() {
    const amount = Math.min(state.energyBank, MAX_ENERGY - state.energy);
    const recovery = Math.max(0,Math.ceil((state.energyAt + 120_000 - Date.now())/1000));
    sheet('Energy',[label(state.energy + ' / ' + MAX_ENERGY + ' Energy'),
      label(state.energy >= MAX_ENERGY ? 'Energy full' : 'Next Energy in ' + Math.floor(recovery/60) + ':' + String(recovery%60).padStart(2,'0')),
      control('Collect banked Energy · ' + state.energyBank,() => {
        const current = Math.min(state.energyBank,MAX_ENERGY - state.energy);
        if (!current) return;
        state.energy += current; state.energyBank -= current;
        if (state.energy === MAX_ENERGY) state.energyAt = Date.now();
        reward(); energy();
      },{disabled:!amount,gold:true}),
      control('Open shop',shop)]);
  }
  function shop() {
    const today = Math.floor(Date.now()/DAY);
    const goods = Village.OFFER.map((name,index) => {
      const price = [5,5,8,12][index];
      const sold = data.shopDay === today && data.bought[name];
      return tile(name + ' · ' + (sold ? 'Sold out' : price + ' gems'),picture('Chest'),() => {
        if (Village.buyChest(state,name)) { reward(); shop(); }
      },{disabled:sold || state.gems<price});
    });
    sheet('Village shop',[label(state.gems + ' gems available'),
      control(data.day >= today ? 'Daily cache collected' : 'Free daily cache',() => {
        if (Village.dailyChest(state)) { reward(); chests(); }
      },{disabled:data.day>=today,gold:true}),
      wrap(goods,'village-grid'),actions([control('Open chest cabinet',chests),control('Energy',energy),control('Market Treasures',market)]),
      label('Real-money gem purchases are unavailable in this build.')]);
  }
  function market() {
    const current = Village.marketStep(state);
    const offers = Village.MARKET.map(({gems,reward:chest},index) => tile(chest + ' · ' + (index<current?'Claimed':gems?gems+' gems':'Free'),picture('Chest'),() => {
      if (Village.takeMarketOffer(state,index)) { reward(); market(); }
    },{disabled:index!==current || state.gems<gems,gold:index===current}));
    sheet('Market Treasures',[label('Claim offers in order. The market refreshes every Monday.'),
      wrap(offers,'village-grid'),control('Open chest cabinet',chests)]);
  }
  function chests() {
    if (data.inbox) { chooseChest(); return; }
    const cards = Object.entries(Village.CHESTS).map(([name,rules]) => {
      const total = data.chests[name] ?? 0;
      const details = rules.choice ? label('Choose one item for your board.') : wrap(rules.drops.map(([type,amount,odds]) =>
        tile('+' + amount + ' ' + type + ' · ' + odds + '%',picture(type))), 'village-drop-grid');
      return elementChest(name,total,details);
    });
    sheet('Chest cabinet',[...cards,control('Village shop',shop)]);
  }
  function elementChest(name,total,details) {
    const card = document.createElement('details');
    const title = element('summary',name + ' · ' + total);
    card.append(title,details,control('Open ' + name,() => {
      const opened = Village.openChest(state,name);
      if (!opened) return;
      reward();
      if (opened.choices) chooseChest();
      else sheet(name,[wrap([picture(opened.resource),element('strong','+' + opened.amount + ' ' + opened.resource)],'village-reveal'),control(opened.resource==='Energy'?'Collect Energy':'Back to chests',opened.resource==='Energy'?energy:chests,{gold:true})]);
    },{disabled:!total,gold:true}));
    return card;
  }
  function chooseChest() {
    if (!data.inbox) { chests(); return; }
    const free = state.board.includes(null);
    sheet(data.inbox.name,[label(free ? 'Choose one item to place on the main board.' : 'Make room on the main board to choose an item.'),
      wrap(data.inbox.choices.map((piece,index) => tile(CHAINS[piece.chain][piece.level],image(art(textureName(piece)+'.png')),() => {
        if (!Village.takeChestItem(state,index)) return;
        reward(); document.getElementById('sheet').close();
      },{disabled:!free,gold:true})),'village-grid')]);
  }
  function album() {
    const sections = Village.ALBUMS.map((name,index) => {
      const collected = Village.ALBUM_CARDS.filter((_,i) => state.cards.includes(index*5+i)).length;
      return wrap([element('h3',name + ' · ' + collected + '/5'),
        wrap(Village.ALBUM_CARDS.map((card,i) => {
          const owned = state.cards.includes(index*5+i);
          const face = tile(owned ? card : 'Undiscovered',picture('Card'));
          face.classList.toggle('missing-card',!owned);
          return face;
        }),'village-grid'),
        control(data.albums.includes(index)?'Reward claimed':'Claim set reward',() => {
          if (Village.claimAlbum(state,index)) { reward(); album(); }
        },{disabled:collected!==5||data.albums.includes(index),gold:true})],'village-section');
    });
    sheet('Village card album',sections);
  }
  function race() {
    const current = data.race, now = Date.now();
    if (!current || (current.ends <= now && (!current.finish || current.claimed))) {
      sheet('Harbour Rally',[label('Complete 8 orders before the two practice rivals. Finish faster to win a better chest.'),
        control('Start rally',() => { if (Village.startRace(state)) { update(); race(); } },{gold:true})]);
      return;
    }
    const minutes = Math.max(0,Math.ceil((current.ends-now)/60_000));
    const labels = [[data.profile.name,current.score],['Juniper',Math.min(8,Math.floor((now-current.starts)/(75*60_000/8)))],['Birch',Math.min(8,Math.floor((now-current.starts)/(120*60_000/8)))]];
    const standings = labels.map(([name,count]) => wrap([label(name + ' · ' + count + '/8'),progress(count,8,name + ' orders')],'village-section'));
    sheet('Harbour Rally',[label(minutes + ' min left · Practice race'),...standings,
      control(current.claimed?'Prize claimed':'Claim race chest',() => {
        const position = Village.claimRace(state);
        if (!position) return;
        reward(); sheet('Rally complete',[label('You finished in place ' + position + '.'),control('Open chest cabinet',chests,{gold:true})]);
      },{disabled:!current.finish||current.claimed,gold:true})]);
  }
  function bonus() {
    sheet('Harbour Bonus Trail',Village.BONUS_STAGES.map((target,index) => wrap([
      label('Serve ' + target + ' orders · ' + Math.min(data.orders,target) + '/' + target),
      progress(Math.min(data.orders,target),target,'Order milestone'),
      control(data.bonus>index?'Claimed':index===1?'Claim chest and scissors':'Claim chest',() => {
        if (Village.claimBonus(state)) { reward(); bonus(); }
      },{disabled:data.bonus!==index||data.orders<target,gold:true}),
    ],'village-section')));
  }
  function generators(back) {
    sheet('Generator space',[label('Orders earn parts for the generators that supplied them. Trade 3 parts for a starter item.'),
      wrap(GENERATORS.map((name,chain) => tile(name + ' · ' + data.parts[chain] + '/3',image(art('sprite_' + chain + '_6.png')),() => {
        if (Village.collectParts(state,chain)) { reward(); generators(back); }
      },{disabled:data.parts[chain]<3||!state.board.includes(null)})),'village-grid'),
      control('Back to inventory',back)]);
  }
  return {profile,energy,shop,chests,album,race,bonus,generators,market};
}
