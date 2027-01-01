import LaneStartLevel

namespace Program.LaneStartEconomics
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneStartRule LaneStartWire LaneStartFund LaneStartCapacity
open LaneEndWire (writeMargin writeBudget)
open LaneEndSigns (wordNat)
open LaneEndRule (State)
variable {s t : SvmState} {m b pos : Raw} {p q n lots : Ptr} {msg : Bytes}

abbrev plan (m b : Raw) (n lots : Ptr) :=
  initial (capital m b) ⟨n.toNat,lots.toNat⟩ (read m.data (154+96*read m.data 150 4) 8)
    (read m.data 80 2) 0 0 ⟨0,0,0,0⟩

def prediction (m b : Raw) (msg : Bytes) :=
  allocate (capital m b) (terms msg) (read m.data (154+96*read m.data 150 4) 8)
    (read m.data 80 2) 0 0 ⟨0,0,0,0⟩

def Valid (m b : Raw) (n lots : Ptr) := room b lots ∧ ready m n

theorem guards : Allowed (capital m b) ⟨n.toNat,lots.toNat⟩ ↔ Valid m b n lots := by
  have max := (word b 42).toNat_lt
  rw [wordNat] at max
  simp only [Allowed,capital,Valid,room,ready,LaneStartDebit.allowed,LaneStartChildren.count,LaneEndCounter.fits]
  omega

theorem predict (hn : n.toNat = read msg 8 8) (hl : lots.toNat = read msg 16 8) {y : State} :
    prediction m b msg = some y ↔ Valid m b n lots ∧ plan m b n lots = y := by
  have eq : terms msg = ⟨n.toNat,lots.toNat⟩ := by rw [hn,hl];rfl
  rw [prediction,eq,LaneStartRule.decision,guards]

theorem hit (ok : Valid m b n lots) :
    allocate (capital m b) ⟨n.toNat,lots.toNat⟩ (read m.data (154+96*read m.data 150 4) 8)
      (read m.data 80 2) 0 0 ⟨0,0,0,0⟩ = some (plan m b n lots) :=
  LaneStartRule.decision.mpr ⟨guards.mpr ok,rfl⟩

theorem margin (ms : m.data.length = 1698) :
    result m n = writeMargin m (plan m b n lots) := by
  rw [host ms]
  rfl

theorem size (bs : b.data.length = 76) : (record b lots).data.length = 76 := by
  have f : 60+8 ≤ b.data.length := by omega
  have g : 68+8 ≤ (LaneEndWire.set b 60 8 (read b.data 60 8 + lots.toNat)).data.length := by
    rw [LaneEndField.len f];omega
  rw [record,LaneEndField.len g,LaneEndField.len f,bs]

theorem budget (im : BytesAt s p b.data) (bs : b.data.length = 76)
    (ok : LaneStart.assign p lots s = .ok () t) :
    room b lots ∧ StoreImage.Updated s t p (record b lots).data ∧ t.stackSp = s.stackSp := by
  have ready := (LaneStartCapacity.receipt im bs).mp ⟨_,ok⟩
  have out := LaneStartCapacity.updated im bs ready
  obtain ⟨a,c,d,e⟩ := ready
  simp only [step im bs,a,c,d,e,and_self,ite_true] at ok
  cases ok
  exact ⟨⟨a,c,d,e⟩,out,rfl⟩

def fresh (pos : Raw) := {pos with data := Creation.zeros 157}

theorem funded (bi : OwnerDual.Both s s (AccountView.dataPtr p) (AccountView.dataPtr q)
    m.data (Creation.zeros 157)) (ms : m.data.length = 1698) :
    (ready m n ∧ ∃ t, LaneStart.fund p q n s = .ok () t ∧
      OwnerDual.Both s t (AccountView.dataPtr p) (AccountView.dataPtr q)
        (writeMargin m (plan m b n lots)).data (LaneStartPosition.funded n.toNat)) ∨
    (¬ready m n ∧ ∃ c t, LaneStart.fund p q n s = .err c t ∧ traceOf t = traceOf s) := by
  rw [exactProgram]
  rcases LaneStartFund.receipt (pos:=fresh m) (n:=n) ms bi rfl (by change read (Creation.zeros 157) 45 8 = 0;decide) with
      ⟨yes,u,ok,im⟩ | ⟨no,err⟩ | ⟨_,full,u,err,im⟩ | ⟨_,_,no,u,err,im⟩
  · rw [margin (b:=b) (lots:=lots) ms] at im
    exact .inl ⟨yes,u,ok,im⟩
  · exact .inr ⟨fun f => no f.1,_,_,err,rfl⟩
  · exact .inr ⟨fun f => (Nat.not_lt.mpr full) f.2.1,_,_,err,im.quiet⟩
  · exact .inr ⟨fun f => no f.2.2,_,_,err,im.quiet⟩

end Program.LaneStartEconomics
