import * as Event from './festival.mjs';

export function connectFestival({state, save, sound, showBoard, sheet}) {
  const $ = id => document.getElementById(id);
  const screen = $('festival'), board = $('festival-board');
  let rotation, run, selected = -1, pointer;
  const node = (tag,text = '',className = '') => {
    const el = document.createElement(tag);
    el.textContent = text;
    el.className = className;
    return el;
  };
  const cells = Array.from({length:Event.SIZE}, (_,index) => {
    const cell = node('button','','festival-cell');
    cell.type = 'button';
    cell.dataset.slot = index;
    cell.addEventListener('click', event => { if (event.detail === 0) select(index); });
    return cell;
  });
  board.append(...cells);

  const picture = theme => 'festival-' + theme.id + '.jpg';
  function prop(theme,level,decorative) {
    const icon = node('span',theme.icons[level],'festival-prop');
    icon.setAttribute('aria-hidden','true');
    const img = node('img');
    img.alt = decorative ? '' : theme.items[level];
    img.draggable = false;
    img.addEventListener('load',() => { icon.firstChild.textContent = ''; });
    img.addEventListener('error',() => { img.hidden = true; });
    img.src = 'festival-' + theme.id + '-' + level + '.png';
    icon.append(img);
    return icon;
  }
  function paint() {
    const {theme} = rotation;
    const focus = board.contains(document.activeElement) ? Number(document.activeElement.dataset.slot) : -1;
    cells.forEach((cell,index) => {
      const piece = run.board[index];
      cell.disabled = !run.started;
      cell.classList.toggle('selected',index === selected);
      cell.classList.toggle('locked',!!piece?.lock);
      cell.classList.toggle('source',!!piece?.generator);
      cell.setAttribute('aria-pressed',String(index === selected));
      cell.setAttribute('aria-label',piece?.generator ? 'Generate with ' + theme.generator : piece ? theme.items[piece.level] + (piece.lock ? ', frozen' : '') : 'Empty cell ' + (index + 1));
      cell.replaceChildren(...(piece ? [piece.generator ? node('span',theme.symbol,'festival-prop') : prop(theme,piece.level,true)] : []));
    });
    if (focus >= 0 && run.started) cells[focus].focus({preventScroll:true});
    $('festival-start').hidden = run.started;
    $('festival-remove').hidden = selected < 0;
    $('festival-chain').replaceChildren(...theme.items.map((name,level) => {
      const row = node('li','','festival-discovery');
      row.title = name;
      row.setAttribute('aria-label',name);
      row.classList.toggle('discovered',level === 0 || run.found[level - 1]);
      row.append(prop(theme,level,true));
      return row;
    }));
    const ready = run.found.filter((found,index) => found && !run.claimed[index]).length + run.credits.length;
    $('festival-rewards').textContent = ready ? 'Rewards · ' + ready : 'Rewards';
    $('festival-rewards').classList.toggle('ready',ready > 0);
    $('festival-energy').textContent = 'Event Energy · ' + (state.eventEnergy ?? 0);
  }

  function status(message) { $('festival-status').textContent = message; }

  function sync(at = Date.now()) {
    if (screen.hidden) return;
    const next = Event.rotation(at);
    if (next.cycle !== rotation?.cycle) {
      const previous = rotation;
      rotation = next;
      run = Event.festival(state,at);
      selected = -1;
      const {theme} = rotation;
      screen.dataset.theme = theme.id;
      screen.style.setProperty('--festival-art','url("' + picture(theme) + '")');
      $('festival-title').textContent = theme.name;
      $('festival-host').textContent = 'Hosted by ' + theme.host;
      $('festival-prompt').textContent = theme.prompt;
      $('festival-next').replaceChildren(...[1,2].map(offset => {
        const upcoming = Event.rotation(rotation.until + (offset - 1) * Event.PERIOD);
        const card = node('article','','festival-next-card');
        const image = node('img');
        image.src = picture(upcoming.theme);
        image.alt = '';
        const date = new Date(upcoming.until - Event.PERIOD).toLocaleDateString(undefined,{month:'short',day:'numeric',timeZone:'Asia/Kolkata'});
        card.append(image,node('strong',upcoming.theme.name),node('span',upcoming.theme.host + ' · ' + date));
        return card;
      }));
      save();
      paint();
      status(run.started ? 'Merge matching items or tap the generator for more.' : 'Match themed items to unlock rewards.');
      if (previous && $('sheet').open) $('sheet').close();
    }
    const minutes = Math.max(0,Math.ceil((rotation.until - at)/60000));
    const hours = Math.floor(minutes / 60);
    $('festival-clock').textContent = hours >= 24 ? Math.floor(hours / 24) + 'd ' + hours % 24 + 'h left'
      : hours ? hours + 'h ' + minutes % 60 + 'm left' : minutes + 'm left';
  }

  function attempt(source,target) {
    const result = Event.move(state,run,source,target);
    if (!result) return false;
    if (result === 'needs-energy') {
      status('Out of Event Energy. Merge on the main board, then tap Collect.');
      return true;
    }
    selected = -1;
    save();
    sound(result === 'merge' ? 'merge' : 'tap');
    paint();
    if (result === 'merge') {
      cells[target].classList.remove('merge-flash');
      requestAnimationFrame(() => cells[target].classList.add('merge-flash'));
    }
    status(result === 'merge' ? 'You made ' + rotation.theme.items[run.board[target].level] + ' · −1 Event Energy' : '');
    return true;
  }

  function select(index) {
    sync();
    if (!run?.started) return;
    if (selected >= 0 && attempt(selected,index)) return;
    const piece = run.board[index];
    if (piece?.generator) {
      selected = -1;
      const item = Event.generate(run);
      if (item >= 0) { save(); sound('tap'); }
      status(item >= 0 ? 'New ' + rotation.theme.items[run.board[item].level] + '.' : 'Board full. Merge or remove an item to make space.');
    } else {
      selected = piece && !piece.lock && selected !== index ? index : -1;
      if (piece?.lock) status('Merge an identical item onto this frozen piece.');
      else if (piece) status(rotation.theme.items[piece.level]);
    }
    paint();
  }

  function slotAt(x,y) {
    const target = document.elementFromPoint(x,y)?.closest('[data-slot]');
    return target && board.contains(target) ? Number(target.dataset.slot) : -1;
  }
  board.addEventListener('pointerdown',event => {
    const cell = event.target.closest('[data-slot]');
    if (!cell || cell.disabled || !event.isPrimary || event.button !== 0) return;
    pointer = {id:event.pointerId,index:Number(cell.dataset.slot),x:event.clientX,y:event.clientY,cycle:rotation.cycle};
    cell.setPointerCapture(event.pointerId);
  });
  board.addEventListener('pointercancel',event => { if (pointer?.id === event.pointerId) pointer = undefined; });
  board.addEventListener('pointerup',event => {
    if (pointer?.id !== event.pointerId) return;
    const start = pointer;
    pointer = undefined;
    sync();
    if (!run.started || start.cycle !== rotation.cycle) return;
    const target = slotAt(event.clientX,event.clientY);
    if (target === start.index && Math.hypot(event.clientX-start.x,event.clientY-start.y) < 10) select(target);
    else if (target >= 0 && !attempt(start.index,target)) status('Drag matching items together or move an item to an empty cell.');
  });

  function showRewards() {
    sync();
    const offer = rotation.cycle;
    const list = node('div','','festival-reward-list');
    const titles = node('div','','festival-reward-head');
    titles.append(node('span','Discover'),node('span','Free'),node('span','VIP'));
    list.append(titles);
    if (run.credits.length) {
      const past = node('button','Claim ' + run.credits.length + ' item rewards from earlier events','gold');
      past.disabled = !run.board.includes(null);
      past.onclick = () => { sync(); if (Event.claimPrevious(run)) { save(); sound('reward'); paint(); } showRewards(); };
      list.append(past);
    }
    const hasSpace = run.board.includes(null);
    Event.FREE.forEach((level,index) => {
      const item = node('div','','festival-reward-row');
      const discovery = node('div',rotation.theme.items[index + 1],'festival-discover');
      discovery.prepend(prop(rotation.theme,index + 1,true));
      const prize = rotation.theme.items[level];
      const free = node('button',(run.claimed[index] ? 'Claimed' : run.found[index] ? 'Claim ' + prize : prize),'festival-free');
      free.prepend(prop(rotation.theme,level,true));
      free.disabled = !hasSpace || !run.found[index] || run.claimed[index];
      free.onclick = () => {
        sync();
        if (offer === rotation.cycle && Event.claim(run,index)) { save(); sound('reward'); paint(); }
        showRewards();
      };
      const vip = node('span','🔒 ' + rotation.theme.items[Event.VIP[index]],'festival-vip');
      vip.prepend(prop(rotation.theme,Event.VIP[index],true));
      item.append(discovery,free,vip);
      list.append(item);
    });
    const content = [list];
    if (!hasSpace) content.push(node('p','Make room on the event board to claim an item.'));
    content.push(node('p','Claimed items go to the event board. VIP pass purchases are unavailable in this preview.'));
    sheet(rotation.theme.name + ' rewards',content);
  }

  $('festival-start').onclick = () => {
    sync();
    run.started = true;
    save();
    paint();
    status('Tap two matching items or drag one onto the other.');
    cells[1].focus({preventScroll:true});
  };
  $('festival-remove').onclick = () => {
    sync();
    if (!Event.discard(run,selected)) return;
    selected = -1;
    save();
    paint();
    status('Item removed.');
  };
  $('festival-rewards').onclick = showRewards;
  $('festival-back').onclick = () => {
    screen.hidden = true;
    pointer = undefined;
    showBoard();
    $('festival-open').focus({preventScroll:true});
  };
  return {open() {
    $('sheet').close();
    $('dashboard').hidden = true;
    screen.hidden = false;
    if (rotation) status(run.started ? 'Merge matching items or tap the generator for more.' : 'Match themed items to unlock rewards.');
    sync();
    $('festival-back').focus({preventScroll:true});
    window.scrollTo(0,0);
  }, sync};
}
