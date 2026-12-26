import type { Address } from "viem";
import { Sunset } from "lucide-react";
import { AnchorHourdb10Abi, AnchorHourdb10Address } from "../contracts";
import { chain, publicClient } from "../lib/chain";
import { G, P, T, day, gd, left, many, who, type Ctx, type Product, type View } from "../studio/kit";

const address = AnchorHourdb10Address[chain.id];
const load = (user: Address) => publicClient.readContract({ address: address!, abi: AnchorHourdb10Abi, functionName: "look", args: [user], authorizationList: undefined });
type Data = Awaited<ReturnType<typeof load>>;
const sample: Data = { time: T, title: "Third Mainland, 6:41pm", startPrice: G(2000), endPrice: G(200), starts: T - 30000n, ends: T + 42000n, copies: 24n, sold: 9n, price: G(1250), last: G(1320), owed: 0n, mine: 1n, over: false, paidOut: false, buyers: [P(1), P(2), P(3)], paid: [G(1320), G(1500), G(1790)] };


function view({ d, me, boss, now }: Ctx<Data>): View {
  const set = d.starts > 0n, over = d.over || (set && now >= Number(d.ends)), span = Number(d.ends - d.starts) || 1, fall = set ? Math.min(1, (now - Number(d.starts)) / span) : 0;
  const price = set ? d.startPrice - (d.startPrice - d.endPrice) * BigInt(Math.round(fall * 1e6)) / 1000000n : 0n;
  return {
    scene: <div className="sky"><i className="dusk" style={{ opacity: fall }} aria-hidden /><b>{!set ? "Your photo" : over ? gd(d.last) : gd(price)}</b><span>{!set ? "The light fades as the price falls" : over ? "Everyone’s final price" : d.title + ", falling now"}</span></div>,
    stats: [["Copies left", set ? String(d.copies - d.sold) : "0"], ["Last bought at", gd(d.last)], over ? ["Drop", "Finished"] : ["Ends in", set ? left(d.ends, now) : "Not started"]],
    title: !set ? (boss ? "Set up your drop" : "Coming soon") : d.owed > 0n ? "You get some back" : over ? "The sun has set" : d.mine ? "You own " + d.mine : "Now, or wait?",
    text: !set ? "Start high, end low, and let people decide what it’s worth." : d.owed > 0n ? "The last price was lower than yours, so the difference is yours." : over ? many(d.sold, "copy", "copies") + " found a home." : "It gets cheaper every second, but there are only " + (d.copies - d.sold) + " left.",
    acts: [!set && boss && { label: "Start the drop", done: "The drop is live", method: "startDrop", fields: [{ key: "title", label: "Photo title", kind: "text", hint: "Third Mainland, 6:41pm" }, { key: "start", label: "Start price (G$)", kind: "gd", hint: "2000" }, { key: "end", label: "End price (G$)", kind: "gd", hint: "200" }, { key: "hours", label: "It lasts", kind: "pick", start: "24", options: [["6", "6 hours"], ["12", "12 hours"], ["24", "1 day"], ["72", "3 days"]] }, { key: "copies", label: "Copies", kind: "number", hint: "24" }], args: (f) => [f.text("title"), f.gd("start"), f.gd("end"), f.int("hours"), f.int("copies")] },
      d.owed > 0n && { label: "Take back " + gd(d.owed), done: "Difference returned", method: "takeDifference" }, set && !over && d.sold < d.copies && { label: "Buy at " + gd(price), done: "It’s yours", method: "buy", args: () => [price], spend: price, say: "If the price ends lower, you get the difference back." },
      over && boss && !d.paidOut && d.sold > 0n && { label: "Collect " + gd(d.last * d.sold), done: "Drop money collected", method: "collect" }],
    list: { title: "Who bought", empty: "Nobody yet. Who goes first?", cards: d.buyers.map((b, i) => ({ id: b + i, title: "Copy " + (Number(d.sold) - i), value: gd(d.paid[i]), note: who(b, me) })) },
  };
}

export const product: Product<Data> = { address, abi: AnchorHourdb10Abi, icon: Sunset, load, sample, view,
  layout: [["photo",["scene","words"]],["hand",["next","extra","stats","list","how"]]],
  how: [
  "The photographer sets a high start price, a low end price, the hours and the copies.",
  "The price falls every second until the drop ends or sells out.",
  "Buy when it feels right. Each copy is an NFT.",
  "Everyone pays the same in the end: the last price anyone paid. If you paid more, you get the difference back."
] };
