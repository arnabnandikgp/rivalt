import PlacementMemberKeep

namespace Program.PlacementTickVisit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open TickAddress (buffer args search)
open TickSelect (derivePage findPage header)
open CollectSequence (bind refused)
open CollectView (View Effect)
open CollectTable (input)
open AccountImage (KeyAt)
variable {s t u v w : SvmState} {ctx r dst buf pid acc p a q : Ptr}
    {k : Key} {raw : Raw} {extra : List Raw} {prior : List Key}

open PlacementTickWindow (Below)
open TickOldCell (saved)
open TickPriorPage (loaded)
variable {n m : Nat}

open PlacementMemberKeep (Local)
open PlacementTickPage (Read)
open TickCell (entry occupied)

structure Visited (s u : SvmState) (ctx r a : Ptr) (extra : List Raw) (prior : List Key)
    (k : Key) (raw : Raw) : Prop where
  level : u.stackSp.toNat+240 = s.stackSp.toNat
  below : Below s u ctx
  marked : View u ctx extra (k :: prior)
  pointer : u.readU64 (ctx+416) = a
  generation : u.readU64 (ctx+240+19) = s.readU64 (r+100)
  page : RiskWire.lookup extra k = some raw
  size : raw.data.length = 4393
  high : 0x400000000 ≤ a.toNat
  data : BytesAt u a raw.data
  checked : let i := (s.readU8 (ctx+240+10)).toNat
            i < 64 ∧ occupied raw i ∧ 0 < (entry raw i).count ∧
            (entry raw i).generation = (s.readU64 (r+100)).toNat

theorem outside (pre : View s ctx extra prior) (hi : ctx.toNat+424 ≤ 0x400000000)
    (page : Read (saved s ctx r) v ctx r (ctx+240) a extra prior k raw)
    (fr : Frame v w 112) :
    Below s (w.writeU64 (ctx+416) a) ctx := by
  have low := pre.lo
  have first := PlacementMemberKeep.below (PlacementMemberKeep.save s ctx r hi) low
  have level : v.stackSp.toNat+128 = s.stackSp.toNat := page.effect.level
  have lev := fr.level
  have last := PlacementMemberKeep.below (PlacementMemberKeep.pointer w ctx a hi) (by omega)
  refine ⟨by change w.stackSp.toNat ≤ _;omega,?_,
    last.quiet.trans (fr.trace.trans (page.effect.trace.trans first.quiet))⟩
  intro j ge
  exact (last.keep j ge).trans ((fr.keep j (by omega)).trans
    ((page.effect.keep j (by change s.stackSp.toNat ≤ _;omega) (.inr (by omega))).trans
    (first.keep j ge)))

theorem words (pre : View s ctx extra prior) (hi : ctx.toNat+424 ≤ 0x400000000)
    (page : Read (saved s ctx r) v ctx r (ctx+240) a extra prior k raw)
    (fr : Frame v w 112) :
    v.readU8 (ctx+240+10) = s.readU8 (ctx+240+10) ∧
    w.readU64 (ctx+240+19) = s.readU64 (r+100) ∧
    (w.writeU64 (ctx+416) a).readU64 (ctx+240+19) = s.readU64 (r+100) := by
  have lo := pre.lo
  have level : v.stackSp.toNat+128 = s.stackSp.toNat := page.effect.level
  have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  have off : (ctx+240+10).toNat = (ctx+240).toNat+10 := u64_add_ofNat_toNat_noWrap (k:=10) (by omega)
  have old : (ctx+240+19).toNat = (ctx+240).toNat+19 := u64_add_ofNat_toNat_noWrap (k:=19) (by omega)
  have dest : (ctx+416).toNat = ctx.toNat+416 := u64_add_ofNat_toNat_noWrap (k:=416) (by omega)
  have gen : w.readU64 (ctx+240+19) = s.readU64 (r+100) := by
    have eq : w.readU64 (ctx+240+19) = v.readU64 (ctx+240+19) :=
      MemBytes.readU64_of_mem_eq (by omega) (fun j ge _ => fr.keep j (by omega))
    rw [eq,TickVisit.generation page.effect lo (by omega),saved,SvmState.readU64_writeU64_same]
  refine ⟨?_,gen,?_⟩
  · have step := page.effect.keep (ctx+240+10) (by change s.stackSp.toNat ≤ _;omega) (.inr (by omega))
    exact step.trans (MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega))
  · rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega),gen]

end Program.PlacementTickVisit
