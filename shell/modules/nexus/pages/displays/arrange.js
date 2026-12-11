.pragma library

// Display arrangement, in desktop pixels. rects: [{ name, x, y, width, height }].

// Where display `name`, dropped at (x, y), ends up. Within `snapDistance` of
// another's edge it goes flush against it, overlapping along that edge, and
// lines up starts, ends and centres within `alignDistance`; further away it
// stays where it was dropped. It never overlaps another display.
function snap(rects, name, x, y, snapDistance, alignDistance) {
    const me = rects.find(r => r.name === name);
    const others = rects.filter(r => r.name !== name);
    if (!me)
        return { x: x, y: y };
    if (others.length === 0)
        return { x: me.x, y: me.y };
    const w = me.width, h = me.height;
    const minOverlap = 40;
    const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));
    const align = (v, start, length, size) => {
        for (const t of [start, start + length - size, start + (length - size) / 2])
            if (Math.abs(v - t) < alignDistance)
                return t;
        return v;
    };
    const overlaps = (cx, cy) => others.some(o => cx < o.x + o.width && cx + w > o.x && cy < o.y + o.height && cy + h > o.y);

    let best = null;
    for (const o of others) {
        const vy = align(clamp(y, o.y - h + minOverlap, o.y + o.height - minOverlap), o.y, o.height, h);
        const vx = align(clamp(x, o.x - w + minOverlap, o.x + o.width - minOverlap), o.x, o.width, w);
        for (const c of [[o.x + o.width, vy], [o.x - w, vy], [vx, o.y + o.height], [vx, o.y - h]]) {
            const p = { x: Math.round(c[0]), y: Math.round(c[1]) };
            if (overlaps(p.x, p.y))
                continue;
            const d = Math.hypot(p.x - x, p.y - y);
            if (!best || d < best.d)
                best = { p: p, d: d };
        }
    }
    if (!best)
        return { x: me.x, y: me.y };
    const free = { x: Math.round(x), y: Math.round(y) };
    if (best.d > snapDistance && !overlaps(free.x, free.y))
        return free;
    return best.p;
}

// The displays the pointer can't reach from `from` (the focused display; else
// the largest): displays only connect where they share a stretch of edge
function unreachable(rects, from) {
    if (rects.length < 2)
        return [];
    const touching = (a, b) => {
        const xTouch = a.x === b.x + b.width || b.x === a.x + a.width;
        const yTouch = a.y === b.y + b.height || b.y === a.y + a.height;
        const xOverlap = a.x < b.x + b.width && b.x < a.x + a.width;
        const yOverlap = a.y < b.y + b.height && b.y < a.y + a.height;
        return (xTouch && yOverlap) || (yTouch && xOverlap);
    };
    const start = rects.find(r => r.name === from) ?? rects.reduce((a, b) => b.width * b.height > a.width * a.height ? b : a);
    const seen = new Set([start.name]);
    const queue = [start];
    while (queue.length > 0) {
        const r = queue.shift();
        for (const o of rects)
            if (!seen.has(o.name) && touching(r, o)) {
                seen.add(o.name);
                queue.push(o);
            }
    }
    return rects.filter(r => !seen.has(r.name)).map(r => r.name);
}

// Where b sits against a, if they share a stretch of edge: "right", "left",
// "below" or "above" (of a); else ""
function side(a, b, tol) {
    const t = tol ?? 0.5;
    const xOverlap = a.x < b.x + b.width - t && b.x < a.x + a.width - t;
    const yOverlap = a.y < b.y + b.height - t && b.y < a.y + a.height - t;
    if (yOverlap && Math.abs(b.x - (a.x + a.width)) <= t)
        return "right";
    if (yOverlap && Math.abs(b.x + b.width - a.x) <= t)
        return "left";
    if (xOverlap && Math.abs(b.y - (a.y + a.height)) <= t)
        return "below";
    if (xOverlap && Math.abs(b.y + b.height - a.y) <= t)
        return "above";
    return "";
}

// b against a's `where` edge, its centre the same fraction along that edge
// in `to` as it is in `from` (a and b each in both: { from, to })
function place(where, a, bFrom, bTo) {
    const out = { width: bTo.width, height: bTo.height };
    if (where === "right" || where === "left") {
        const f = (bFrom.y + bFrom.height / 2 - a.from.y) / a.from.height;
        out.x = where === "right" ? a.to.x + a.to.width : a.to.x - bTo.width;
        out.y = a.to.y + f * a.to.height - bTo.height / 2;
    } else {
        const f = (bFrom.x + bFrom.width / 2 - a.from.x) / a.from.width;
        out.y = where === "below" ? a.to.y + a.to.height : a.to.y - bTo.height;
        out.x = a.to.x + f * a.to.width - bTo.width / 2;
    }
    return out;
}

// The layout at real sizes. rects: desktop ones with { pw, ph }, their size
// in millimetres; perMm: desktop pixels per millimetre, so both read alike.
// From the largest display out, each one that touches an already placed one
// goes against the same edge at real size, as far along it; the rest stay
// where they are on the desktop.
function physical(rects, perMm) {
    const out = {};
    if (rects.length === 0)
        return out;
    const size = r => ({ width: r.pw * perMm, height: r.ph * perMm });
    const start = rects.reduce((a, b) => b.width * b.height > a.width * a.height ? b : a);
    out[start.name] = Object.assign({ x: start.x, y: start.y }, size(start));
    const queue = [start];
    while (queue.length > 0) {
        const a = queue.shift();
        for (const b of rects) {
            if (out[b.name])
                continue;
            const where = side(a, b);
            if (!where)
                continue;
            out[b.name] = place(where, { from: a, to: out[a.name] }, b, size(b));
            queue.push(b);
        }
    }
    for (const r of rects)
        if (!out[r.name])
            out[r.name] = Object.assign({ x: r.x, y: r.y }, size(r));
    return out;
}

// Where a display dropped at (x, y) in the real-size layout goes on the
// desktop: against the nearest one's edge on the side it's on, as far along
// it, so the pointer can cross (the real-size layout itself doesn't snap).
function fromPhysical(rects, phys, name, x, y) {
    const me = rects.find(r => r.name === name);
    if (!me)
        return { x: x, y: y };
    const at = { x: x, y: y, width: phys[name].width, height: phys[name].height };
    // The nearest other display, and which side of it this one is on
    let best = null;
    for (const o of rects) {
        if (o.name === name)
            continue;
        const p = phys[o.name];
        const gaps = {
            right: at.x - (p.x + p.width),
            left: p.x - (at.x + at.width),
            below: at.y - (p.y + p.height),
            above: p.y - (at.y + at.height)
        };
        const where = Object.keys(gaps).reduce((a, b) => gaps[b] > gaps[a] ? b : a);
        const gap = Math.max(0, gaps[where]);
        if (!best || gap < best.gap)
            best = { o: o, where: where, gap: gap };
    }
    const desk = best ? place(best.where, { from: phys[best.o.name], to: best.o }, at, me) : { x: x, y: y };
    // Against another there: flush on the desktop too, overlapping enough to
    // cross. Else where it's dropped, unless that overlaps one
    return snap(rects, name, desk.x, desk.y, best ? Infinity : 1, 0);
}
