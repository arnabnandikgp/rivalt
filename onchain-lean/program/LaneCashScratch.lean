import LaneCashRemoval

namespace Program.LaneCashScratch
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open GovernInput (Frame)
open TickCell (occupied entry ptr)
open LaneCashPayRun (Refusal)
open LaneCashCellCount (Input)
variable {s t v : SvmState} {p m b ctx : Ptr} {g : Nat} {d : Venue.Tick.Cell}
    {x : Venue.Tick.Member} {i : Nat} {raw : Raw}

theorem route (tag : s.readU8 (ctx+240) = 1) (page : s.readU64 (ctx+416) = p)
    (room : 17179869184 ≤ p.toNat ∧ p.toNat+4393 < 2^64) :
    LaneCashPast.remove ctx s =
      (Tick.cellAt p (ctx+240) >>= fun b => LaneCashRemoval.run b (ctx+240)) s := by
  have head : loadU8 (ctx+240) 0 s = .ok 1 s := by
    simp only [loadU8,rawLoadU8,UInt64.add_zero,tag]
  have get : loadU64 ctx 416 s = .ok p s := by rw [← page];rfl
  rw [LaneCashPast.remove,bind head,ite_eq_left (by decide),bind get,
    bind (inputAddr_ok (room := 4393) room.1 room.2 s)]
  simp only [LaneCashRemoval.run,LaneCashCellCopy.reserve,LaneCashRemoval.gate,
    LaneCashReduced.dropOne,LaneCashSubtract.subtract,LaneCashCellCheck.run,
    GovernRole.assoc,CreateInvoke.pureBind]

theorem cellInput (h : TickBody.AtCell t p m i raw x) (depth : 128 ≤ t.stackSp.toNat)
    (ok : TickInspect.valid (entry raw i) x.q) (pos : 0 < (entry raw i).count) :
    Input t (ptr p i) m (entry raw i) x := by
  obtain ⟨atCell,fit,_,_⟩ := TickCell.room h.data h.size h.off
  have lo := h.lo
  have sep := h.sep
  have high := h.data.fits
  rw [h.size] at high
  exact ⟨⟨depth,by omega,by omega⟩,lo,by omega,⟨_,TickCell.decoded h.data h.size h.off⟩,
    h.member,ok,h.limits,pos⟩

theorem check (h : TickBody.Input s p (ctx+240) i raw x) (depth : 240 ≤ s.stackSp.toNat)
    (tag : s.readU8 (ctx+240) = 1) (page : s.readU64 (ctx+416) = p)
    (room : 17179869184 ≤ p.toNat ∧ p.toNat+4393 < 2^64)
    (present : occupied raw i) (ok : TickInspect.valid (entry raw i) x.q)
    (gen : (entry raw i).generation = g) (pos : 0 < (entry raw i).count) :
    ((∃ d, Venue.Tick.remove (entry raw i) x g = some d) ∧
      ∃ v, LaneCashPast.remove ctx s = .ok () v ∧ Frame s v 240) ∨
    (Venue.Tick.remove (entry raw i) x g = none ∧ Refusal s (LaneCashPast.remove ctx)) := by
  obtain ⟨t,fr,here,_,selected⟩ := TickBody.start h
  have load := (selected _ _).mpr ⟨present,ok,rfl,rfl⟩
  have level := fr.level
  have step := route tag page room
  rw [bind load] at step
  rcases LaneCashRemoval.decision (cellInput here (by omega) ok pos) gen with
    ⟨yes,v,op,last⟩|⟨no,code,v,err,tr⟩
  · exact Or.inl ⟨yes,v,step.trans op,GovernInput.compose fr last⟩
  · exact Or.inr ⟨no,code,v,step.trans err,tr.trans fr.trace⟩

end Program.LaneCashScratch
