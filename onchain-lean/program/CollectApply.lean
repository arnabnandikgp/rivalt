import CollectLogged
import CollectCopy

namespace Program.CollectApply
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents EventBuffer FundBuffer CollectLog Portfolio WideMemory CollectLogSource CollectCredit CollectQuote CollectDistribution CollectCharge CollectLogFrame CollectLogged CollectProgress CollectSerialized

/-! Retain the prepared row and the original margin across the
credit and log. The last memcpy overwrites exactly 48 bytes. -/
variable {s t u : SvmState} {ctx a r l p seq : Ptr} {m : Raw} {i : Nat}
    {domain account : Key} {total paid : Nat} {f : Custody.State} {x : Row}

structure Margin (s : SvmState) (a r l : Ptr) (m : Raw) : Prop where
  image : BytesAt s a m.data
  low : r.toNat+80 ≤ a.toNat
  high : a.toNat+m.data.length ≤ l.toNat

theorem retained (pos : Position s ctx (slot a i) r l p m i domain account)
    (margin : Margin s a r l m) (data : SlotData s r x)
    (done : Receipt s u ctx r l p seq domain account x total paid f) :
    BytesAt u a m.data ∧ BytesAt u r (CollectCopy.body x) := by
  obtain ⟨v,eff,stable⟩ := done.changes
  obtain ⟨a1,a2,a3,a4⟩ := pos.layout
  have lo := pos.record.below
  have left := margin.low
  have right := margin.high
  refine ⟨transport margin.image ?_,transport (CollectCopy.bytes data (by omega)) ?_⟩
  · intro j ge lt
    exact (stable j (by omega)).trans (keep pos eff j (.inr (.inr (.inl (by omega)))))
  · intro j ge lt
    simp only [CollectCopy.body,Cross.enc,List.length_append,width] at lt
    exact (stable j (by omega)).trans (keep pos eff j (.inr (.inl (by omega))))

structure Applied (s t : SvmState) (ctx a r l p seq : Ptr) (m : Raw) (i : Nat)
    (domain account : Key) (x : Row) (total paid : Nat) (f : Custody.State) : Prop where
  effects : ∃ u, Receipt s u ctx r l p seq domain account x total paid f ∧
    StoreImage.Updated u t a (Cross.updateSlot m i (settled x)).data
  trace : traceOf t = traceOf (OwnerTriple.logged s [event s p seq domain account x total paid])
  level : t.stackSp.toNat + 264 = s.stackSp.toNat

theorem written (pos : Position s ctx (slot a i) r l p m i domain account)
    (margin : Margin s a r l m) (data : SlotData s r x)
    (done : Receipt s u ctx r l p seq domain account x total paid f) :
    ∃ y, memcpy (slot a i+28) r 48 u = .ok () y ∧
      Applied s y ctx a r l p seq m i domain account x total paid f := by
  obtain ⟨im,src⟩ := retained pos margin data done
  have size := pos.record.room
  have lo := margin.low
  have len : (CollectCopy.body x).length = 48 := by simp [CollectCopy.body,Cross.enc,width]
  obtain ⟨ok,out⟩ := CreateStore.copy im src (154+96*i+28) 48 len (by decide)
    (by change _ + 48 ≤ _;omega) (.inr (by omega))
  rw [UInt64.ofNat_add,← UInt64.add_assoc] at ok out
  exact ⟨_,ok,⟨u,done,out⟩,out.quiet.trans done.trace,done.stack⟩

theorem charged (lookup : Collect.shard ctx (slot a i) t = .ok p s)
    (pos : Position s ctx (slot a i) r l p m i domain account)
    (margin : Margin s a r l m) (data : SlotData s r x)
    (h : CollectQuote.Inputs s ctx r l total paid (due x).toNat f)
    (market : x.market = RiskWire.marketAt m i) (leg : x.leg = RiskWire.readLeg m i)
    (before : 0 < value t (r+48))
    (yes : CollectEffect.FitsCredit s p (due x).toNat (surplus total paid (due x).toNat) seq) :
    ∃ y, Collect.applyRow ctx (slot a i) r l t = .ok () y ∧
      Applied s y ctx a r l p seq m i domain account x total paid f := by
  obtain ⟨u,ok,done⟩ := CollectLogged.logged lookup pos h market leg data.checkpoint yes
  obtain ⟨y,last,post⟩ := written pos margin data done
  rw [CollectCopy.pay before,CollectSequence.bind ok]
  exact ⟨y,last,post⟩

end Program.CollectApply
