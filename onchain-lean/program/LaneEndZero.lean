import LaneEndResidualWrites

namespace Program.LaneEndZero
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open LaneEndFrame LaneEndAdvance LaneEndFunding LaneEndTailKeys
open LaneEndRule LaneEndCredit LaneEndEligibility
open AccountView (dataPtr)
variable {d : Loc} {m l p b n pid : Ptr} {budget : Raw} {k : Bool}

def state (budget ma lane pos : Raw) := initial budget ma lane pos 0 0 LaneEndWitness.empty.ledger

def execute (b m l p n pid : Ptr) (k : Bool) : SolanaM Unit := do
  LaneEnd.eligible (dataPtr m) (dataPtr l) (dataPtr p) k
  LaneEndPay.release m p n pid
  LaneEndSteps.tail b m l p k

theorem validate (p : Ptr) (s : SvmState) :
    LaneEndResidual.validate p 0 0 s = .ok () s := by
  rw [LaneEndResidual.validate]
  rfl

theorem skip (im : At s (dataPtr p) 157 pos) (z : read pos.data 149 8 = 0) :
    LaneEndPay.release m p 0 pid s = .ok () s := by
  have size := im.size
  have eq : s.readU64 (dataPtr p+149) = 0 :=
    (OwnerRead.wordAt im.image 149 (by omega)).trans ((LaneEndSigns.wordZero pos 149).mpr z)
  have a : SolanaM.require ((0:Ptr) <= 64) 6011 s = .ok () s := rfl
  have c : loadU64 (dataPtr p) 149 s = .ok 0 s := by
    change SvmStep.ok (s.readU64 (dataPtr p+149)) s = _
    rw [eq]
  rw [LaneEndPay.release,MakerClock.bind a,MakerClock.bind (validate p s),MakerClock.bind c]
  rfl

variable (h : Setup s b m l p d ma lane pos) (start : Input s b d budget ma lane pos)
    (z : read pos.data 149 8 = 0)
    (slots : read ma.data 150 4 ≤ 16) (live : (byte lane 190).toNat = 1 ∨ (byte lane 190).toNat = 2)
    (opened : byte pos 44 = 0)

include start z
theorem funds : Funded ma pos (state budget ma lane pos).money LaneEndWitness.empty.ledger := by
  have a : (state budget ma lane pos).money.fraction = 0 := z
  have c : LaneEndMoney.credit (state budget ma lane pos).money = 0 := by
    rw [LaneEndMoney.credit,ite_eq_left a]
  exact ⟨start.margin.size,start.position.size,rfl,rfl,.inl a,by rw [c];rfl,.inl c⟩

theorem unchanged :
    Input s b d budget (credited ma (state budget ma lane pos).money) lane (drained pos) := by
  have a : (state budget ma lane pos).money.fraction = 0 := z
  have c : LaneEndMoney.credit (state budget ma lane pos).money = 0 := by
    rw [LaneEndMoney.credit,ite_eq_left a]
  have msize := start.margin.size
  have psize := start.position.size
  have nm : credited ma (state budget ma lane pos).money = ma := by
    rw [credited,c,Nat.add_zero]
    change {ma with data := put ma.data 83 (encode 8 (read ma.data 83 8))} = ma
    rw [LaneEndPrior.restore _ _ _ (by omega)]
  have np : drained pos = pos := by
    have q := LaneEndPrior.restore pos.data 149 8 (by omega)
    rw [z] at q
    change {pos with data := put pos.data 149 (encode 8 0)} = pos
    rw [q]
  rw [nm,np]
  exact start

include h slots live opened in
theorem run (pid : Ptr) (k : Bool) :
    execute b m l p 0 pid k s =
      if withdrawable (state budget ma lane pos) k then LaneEndSteps.tail b m l p k s
      else .err 6012 s := by
  have im : Image s d.m d.l d.p ma lane pos :=
    ⟨start.margin.image,start.margin.size,slots,start.book.image,start.book.size,
      start.position.image,start.position.size,live,opened⟩
  have rule := step (budget:=budget) (prior:=0) (seq:=0) (ledger:=LaneEndWitness.empty.ledger) im k
  have cleared : withdrawable {(state budget ma lane pos) with shard := 0} k =
      withdrawable (state budget ma lane pos) k := by
    simp [withdrawable,flat,state,initial,z]
  rw [h.owner,h.book,h.isolate,← state,cleared] at rule
  have imP := start.position
  rw [h.isolate] at imP
  unfold execute
  rw [OwnerProof.test] at rule
  split
  · rename_i yes
    rw [ite_eq_left yes] at rule
    rw [MakerClock.bind rule,MakerClock.bind (skip (m:=m) (pid:=pid) imP z)]
  · rename_i no
    rw [ite_eq_right no] at rule
    exact LaneEndCounter.fail rule _

include h slots live opened

theorem accepted {y : State} (pid : Ptr) (yes : settle (state budget ma lane pos) k = some y) :
    ∃ t, execute b m l p 0 pid k s = .ok () t ∧
      LaneEndTail.Commit s t b d budget ma lane pos (state budget ma lane pos) y ∧
      traceOf t = traceOf (OwnerTriple.logged s
        (LaneEndEvents.events s.slot budget ma lane pos (state budget ma lane pos) y)) := by
  have ready := (LaneEndRule.decision.mp yes).1
  obtain ⟨t,done,out⟩ := LaneEndTail.success h (funds start z) (unchanged start z) opened ready rfl yes
  refine ⟨t,?_,out,?_⟩
  · rw [run h start z slots live opened,ite_eq_left ready]
    exact done
  · have frac : (state budget ma lane pos).money.fraction = 0 := z
    rw [LaneEndEvents.events,ite_eq_left frac,List.nil_append]
    exact out.trace

theorem denied (pid : Ptr) (no : settle (state budget ma lane pos) k = none) :
    ∃ code t, execute b m l p 0 pid k s = .err code t ∧
      (code = 6012 ∨ code = 6009 ∨ code = 6010) ∧ traceOf t = traceOf s ∧
      OwnerReceipt.visible s (.err code t) = s := by
  rw [run h start z slots live opened]
  split
  · rename_i ready
    obtain ⟨c,t,done,err,trace,back⟩ :=
      LaneEndTail.refusal h (funds start z) (unchanged start z) opened ready rfl no
    exact ⟨c,t,done,.inr err,trace,back⟩
  · exact ⟨6012,s,rfl,.inl rfl,rfl,rfl⟩

theorem decision (pid : Ptr) (k : Bool) :
    (∃ t, execute b m l p 0 pid k s = .ok () t) ↔ ∃ y, settle (state budget ma lane pos) k = some y := by
  cases chosen : settle (state budget ma lane pos) k with
  | none =>
    obtain ⟨c,t,no,_⟩ := denied h start z slots live opened pid chosen
    simp [no]
  | some y =>
    obtain ⟨t,done,_⟩ := accepted h start z slots live opened pid chosen
    exact ⟨fun _ => ⟨y,rfl⟩,fun _ => ⟨t,done⟩⟩

end Program.LaneEndZero
