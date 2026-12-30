import PlaceStages

namespace Program.PlaceOutcome
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlaceAdvance (Room)
open PlaceStages (Inputs seq nonce parent logs)
variable {s : SvmState} {p r : Ptr} {margin record : Bytes} {packed complete : Bool}

def Available (margin record : Bytes) :=
  Wire.read record 108 8 + 1 < 2^64 ∧ Wire.read margin 101 8 + 1 < 2^64 ∧
    Wire.read record 116 8 + 1 < 2^64

def Expected (packed complete : Bool) (margin record : Bytes) : Option Ptr :=
  if packed ∧ 2^64 ≤ Wire.read record 108 8+1 then some 6010
  else if ¬complete then some 6028
  else if Wire.read record 108 8+1 < 2^64 ∧ Wire.read margin 101 8+1 < 2^64 ∧
          Wire.read record 116 8+1 < 2^64 then none
  else some 6010

def attempted (packed : Bool) (record : Bytes) :=
  logs (packed && decide (Wire.read record 108 8+1 < 2^64)) record

structure Updated (s t : SvmState) (p r : Ptr) (packed : Bool) (margin record : Bytes) : Prop where
  marginSeq : (t.readU64 (p+101)).toNat = Wire.read margin 101 8+1
  recordSeq : (t.readU64 (r+108)).toNat = Wire.read record 108 8+1
  orderNonce : (t.readU64 (r+116)).toNat = Wire.read record 116 8+1
  trace : traceOf t = traceOf (OwnerTriple.logged s (attempted packed record))
  kept : ∀ z : Ptr, s.stackSp.toNat ≤ z.toNat →
    (z.toNat < p.toNat+101 ∨ p.toNat+109 ≤ z.toNat) →
    (z.toNat < r.toNat+108 ∨ r.toNat+124 ≤ z.toNat) → t.mem z = s.mem z

theorem reads (h : Inputs s p r margin record) :
    (parent margin).toNat = Wire.read margin 101 8 ∧
    (seq record).toNat = Wire.read record 108 8 ∧
    (nonce record).toNat = Wire.read record 116 8 := by
  have a : s.readU64 (p+101) = parent margin := PlaceTerms.atWord h.ma.image 101 h.maWidth
  have b : s.readU64 (r+116) = nonce record := PlaceTerms.atWord h.recBytes.image 116 h.recWidth
  rw [← a,← b]
  exact ⟨read64 h.ma.image 101 h.maWidth,PlaceStages.seqRead h,
    read64 h.recBytes.image 116 h.recWidth⟩

theorem room (h : Inputs s p r margin record) :
    Room (seq record) (parent margin) (nonce record) ↔ Available margin record := by
  obtain ⟨a,b,c⟩ := reads h
  rw [Room,a,b,c,Available]

theorem run (h : Inputs s p r margin record) (packed complete : Bool) :
    match Expected packed complete margin record with
    | none => ∃ t, PlaceExit.finish p r packed complete s = .ok () t ∧
        Updated s t p r packed margin record
    | some code => ∃ t, PlaceExit.finish p r packed complete s = .err code t ∧
        traceOf t = traceOf (OwnerTriple.logged s (attempted packed record)) ∧
        ∀ z : Ptr, s.stackSp.toNat ≤ z.toNat → t.mem z = s.mem z := by
  by_cases early : packed = true ∧ 2^64 ≤ Wire.read record 108 8+1
  · obtain ⟨rfl,late⟩ := early
    have no := Nat.not_lt.mpr late
    have log : attempted true record = [] := by
      simp [attempted,no,logs]
    simp only [Expected,late,and_self,ite_true,log,OwnerTriple.noneLogged]
    exact ⟨s,PlaceStages.before h no,rfl,fun _ _ => rfl⟩
  have ready : packed = true → Wire.read record 108 8+1 < 2^64 := by
    intro yes;exact Nat.lt_of_not_ge (fun ge => early ⟨yes,ge⟩)
  have log : attempted packed record = logs packed record := by
    cases packed
    · rfl
    · simp [attempted,ready rfl]
  obtain ⟨u,event,step⟩ := PlaceStages.after h ready complete
  have trace := event.trace
  rw [← log] at trace
  rw [Expected,ite_eq_right early]
  cases complete
  · simp only [Bool.false_eq_true,not_false_eq_true,ite_true]
    exact ⟨u,step.trans PlaceAdvance.extra,trace,event.keep⟩
  simp only [not_true_eq_false,ite_false]
  by_cases ok : Available margin record
  · unfold Available at ok
    rw [ite_eq_left ok]
    have valid := (room h).mpr ok
    have bound := h.recBytes.image.fits
    have width := h.recWidth
    have change := PlaceAdvance.exactWrites (s := u) valid h.apart (by omega)
    obtain ⟨a,b,c⟩ := reads h
    refine ⟨_,step.trans (PlaceAdvance.advance valid),?_,?_,?_,change.quiet.trans trace,?_⟩
    · rw [change.margin,a]
    · rw [change.execution,b]
    · rw [change.order,c]
    · intro z hi left right
      exact (change.frame z left right).trans (event.keep z hi)
  · have no := ok
    unfold Available at ok
    rw [ite_eq_right ok]
    exact ⟨u,step.trans (PlaceAdvance.exhausted (mt (room h).mp no)),trace,event.keep⟩

theorem completeIff (h : Inputs s p r margin record) :
    (∃ t, PlaceExit.finish p r packed complete s = .ok () t) ↔
      complete = true ∧ Available margin record := by
  have ok : Expected packed complete margin record = none ↔
      complete = true ∧ Available margin record := by
    unfold Expected Available
    cases complete <;> split <;> simp <;> grind
  have proof := run h packed complete
  rw [← ok]
  cases eq : Expected packed complete margin record with
  | none =>
    rw [eq] at proof
    obtain ⟨u,step,_⟩ := proof
    exact ⟨fun _ => rfl,fun _ => ⟨u,step⟩⟩
  | some code =>
    rw [eq] at proof
    obtain ⟨u,step,_⟩ := proof
    simp [step]

end Program.PlaceOutcome
