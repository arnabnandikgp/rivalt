import CancelMovementPlan

namespace Program.CancelMovementVisit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementMemberDecision (kind Built)
open PlacementMemberSource (Source)
open TickMemberRead (orders)
open Venue.Release (leg)
open PlacementSite (Data origin site shard)
open BankReleaseMark (Mark)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {ctx a l r held dest : Ptr} {ip rec layout : Raw}
open CancelMovementSlot (count changed preserved)
open CancelMovement (prepare plan select check)
open CancelMovementBranch (target)
open PlacementMemberWidth (Eligible)
open TickMemberImage (Image)
open TickMemberTag (tag)
open CancelMovementMember (Prepared admitted idleBytes)
open PlacementBefore (cost)
open PlacementMemberKeep (Local)
open CollectView (View)
variable {extra : List Raw} {prior : List Key}
open CancelMovementPlan (lookup capacity)
open PlacementTickWindow (Below)
variable {k : Key} {raw : Raw}

structure Arrival (u : SvmState) (ctx : Ptr) (ip layout : Raw)
    (extra : List Raw) (prior : List Key) (k : Key) (raw : Raw) : Prop where
  view : View u ctx extra (k :: prior)
  selected : RiskWire.lookup extra k = some raw
  size : raw.data.length = 4393
  high : 0x400000000 ≤ (u.readU64 (ctx+416)).toNat
  data : BytesAt u (u.readU64 (ctx+416)) raw.data
  marked : Mark u (ctx+240) (site ip layout) (origin ip)

theorem ready (hit : Arrival u ctx ip layout extra prior k raw)
    (hi : ctx.toNat+424 ≤ 0x400000000) (deep : 224 ≤ u.stackSp.toNat) :
    TickBody.Input u (u.readU64 (ctx+416)) (ctx+240) (site ip layout).offset raw (origin ip) := by
  have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  have := hit.view.lo
  have := hit.high
  exact BankReleaseMark.real hit.marked hit.data hit.size deep (by omega) (by omega)
    (Venue.Tick.splitTick (origin ip) (word layout 46).toNat).1

def depth (ip : Raw) : Nat := if kind ip = 1 then 224 else 0

structure Outcome (s u : SvmState) (ctx : Ptr) (ip layout : Raw)
    (extra : List Raw) (prior : List Key) : Prop where
  frame : Below s u ctx
  level : u.stackSp.toNat+depth ip = s.stackSp.toNat
  index : u.readU8 (ctx+240) = kind ip
  idle : kind ip ≠ 1 → BytesAt u (ctx+240) (idleBytes ip) ∧ View u ctx extra prior
  live : kind ip = 1 → ∃ k raw, Arrival u ctx ip layout extra prior k raw

theorem pageFrame (view : View t ctx extra prior) (hi : ctx.toNat+424 ≤ 0x400000000)
    (page : PlacementTickPage.Read t v ctx r (ctx+240) dest extra prior k raw)
    (mark : Mark t (ctx+240) (site ip layout) (origin ip)) :
    let u := v.writeU64 (ctx+416) dest
    Below t u ctx ∧ u.stackSp.toNat+128 = t.stackSp.toNat ∧
      u.readU8 (ctx+240) = t.readU8 (ctx+240) ∧ Arrival u ctx ip layout extra prior k raw := by
  have lo := view.lo
  have level := page.effect.level
  have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  have endAt : (ctx+416).toNat = ctx.toNat+416 := u64_add_ofNat_toNat_noWrap (k:=416) (by omega)
  have store := PlacementMemberKeep.pointer v ctx dest hi
  have frame := PlacementMemberKeep.below store page.view.lo
  have marked := BankReleaseMark.afterLookup mark page.effect lo (by omega) (ptr:=ctx+416)
    (by omega) (by omega) dest
  have low := page.high
  refine ⟨⟨?_,?_,frame.quiet.trans page.effect.trace⟩,level,?_,
    PlacementMemberKeep.view page.view hi store,page.selected,page.size,?_,?_,marked⟩
  · change v.stackSp.toNat ≤ t.stackSp.toNat
    omega
  · intro z ge
    exact (frame.keep z ge).trans (page.effect.keep z (by omega) (.inr (by omega)))
  · change (v.writeU64 (ctx+416) dest).mem (ctx+240) = t.mem (ctx+240)
    rw [MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]
    exact page.effect.keep _ (by omega) (.inr (by omega))
  · rw [MemBytes.readU64_writeU64_self];exact low
  · rw [MemBytes.readU64_writeU64_self]
    exact FundEvent.move page.data (fun z ge _ => frame.keep z (by omega))

end Program.CancelMovementVisit
