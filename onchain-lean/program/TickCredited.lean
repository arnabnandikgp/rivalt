import TickEnter

namespace Program.TickCredited
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage TickCell
open TickPatch TickStore TickDelta TickCounter TickInspect TickPost TickBody TickGeneration TickEnter

variable {s t : SvmState} {a m : Ptr} {i : Nat} {raw : Raw} {x : Venue.Tick.Member}
    {stay : Bool} (h : AtCell s a m i raw x) (v : valid (entry raw i) x.q)
    (ok : accept (join (entry raw i) x stay))

include h v ok in
theorem changed (cap : Ptr) :
    let p := ptr a i
    let c := entry raw i
    let d := join c x stay
    let w := stamped s p m c x stay
    ∃ t, TickStamp.Effect s w p m d ∧ Result w t a i raw d ∧
      ∀ u, place a p m cap (s.readU32 p) w = .ok () u ↔
        valid d x.q ∧ d.q.natAbs ≤ cap.toNat ∧ u = t := by
  let p := ptr a i
  let c := entry raw i
  let d := join c x stay
  let w := stamped s p m c x stay
  let n := s.readU32 p
  let prior := s.readU64 (wholeAt a i)
  let funds := s.readU64 (m+75)
  have current : cell s p prior = c := TickCell.decoded h.data h.size h.off
  have num : n.toNat = c.count := congrArg Venue.Tick.Cell.count current
  have gen : (s.readU64 (p+4)).toNat = c.generation := congrArg Venue.Tick.Cell.generation current
  have whole : (prior.toNat : Int) = c.whole := congrArg Venue.Tick.Cell.whole current
  have paid : (funds.toNat : Int) = x.cash/Portfolio.unit := h.whole
  have bounds := (TickRemainder.bounded v h.limits).2.2.2.2.2.2 stay
  obtain ⟨qty,weight,cash,small,lo,hi⟩ := bounds
  have fits : FitsCell d := ⟨qty,weight,cash,small⟩
  have capWhole : d.whole < 2^64 := hi
  have total : (prior.toNat : Int)+funds.toNat = d.whole := by rw [whole,paid];rfl
  have units : ((prior+funds).toNat : Int) = d.whole := by
    rw [UInt64.toNat_add,Nat.mod_eq_of_lt (by omega)];omega
  have wholeOut : (prior+funds).toNat = (d.whole%2^64).toNat := by omega
  have count : (n+1).toNat = d.count := by
    have max : c.count+1 < 2^32 := ok.1
    rw [UInt32.toNat_add,UInt32.toNat_one,num,Nat.mod_eq_of_lt max]
    rfl
  have lay := layout h.data h.size h.off
  have sep := h.sep
  obtain ⟨_,slot,_,top,off⟩ := lay
  have eff : TickStamp.Effect s w p m d := TickStamp.result gen ok
    (by unfold p;omega) (by unfold p;omega)
  have fields := TickStamp.preserved h eff
  have plan : Plan w a m i raw c d x (n+1) (prior+funds) true false :=
    ⟨layout h.data h.size off,h.sep,fields.bits,fields.slot,fields.member,eff.gen,count,wholeOut,
      fun _ => Nat.succ_ne_zero _,by simp,by simp,rfl,rfl,rfl⟩
  obtain ⟨t,res,run⟩ := TickBody.checked plan fits units h.limits
    (by rw [eff.level];exact h.stack) (by rw [eff.level];exact h.lo) (some cap)
  refine ⟨t,eff,res,?_⟩
  intro u
  rw [placed h cap stay ok]
  exact (run u).trans (by simp [ceiling,d,c])

end Program.TickCredited
