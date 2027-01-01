import MakerExitFields
import CreateStore

namespace Program.MakerExitWrite
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
/- The caller checks the registration, margin kind and closed flag.
Both increments are checked before any store. -/
@[noinline] def close (r m : Ptr) : SolanaM Unit := do
  Owner.clear m
  SolanaM.require ((← loadU64 m 83) == 0 && (← loadU16 m 99) == 0) 6012
  let seq ← loadU64 m 101
  SolanaM.require (seq != 0xffffffffffffffff) 6010
  let epoch ← loadU64 r 206
  SolanaM.require (epoch != 0xffffffffffffffff) 6010
  storeU64 m 101 (seq+1)
  storeU8 m 82 1
  storeU64 r 206 (epoch+1)
  storeU8 r 214 0

def changed (s : SvmState) (r m seq epoch : Ptr) :=
  (((s.writeU64 (m+101) seq).writeU8 (m+82) 1).writeU64 (r+206) epoch).writeU8 (r+214) 0

def apply (s : SvmState) (r m : Ptr) (reg margin : Raw) : SvmStep Unit :=
  if Venue.Owner.clear margin && word margin 83 == 0 && Wire.read margin.data 99 2 == 0 then
    match Transfer.next (word margin 101),Transfer.next (word reg 206) with
    | some seq,some epoch => .ok () (changed s r m seq epoch)
    | _,_ => .err 6010 s
  else .err 6012 s

theorem increment (n : Ptr) :
    (n != 0xffffffffffffffff) = true ↔ n < Custody.largest := by
  rw [bne_iff_ne,UInt64.lt_iff_toNat_lt,Ne,← UInt64.toNat_inj,
    show (0xffffffffffffffff:Ptr).toNat = 18446744073709551615 by rfl,
    show Custody.largest.toNat = 18446744073709551615 by rfl]
  have := n.toNat_lt
  omega

theorem run {s : SvmState} {r m : Ptr} {reg margin : Raw}
    (a : BytesAt s r reg.data) (b : BytesAt s m margin.data)
    (first : reg.data.length = 215) (second : margin.data.length = 1698)
    (cap : Wire.read margin.data 150 4 ≤ 16) :
    close r m s = apply s r m reg margin := by
  have clear := OwnerProof.clearMarginOutcome (OwnerRead.margin b second cap)
  have held : s.readU64 (m+83) = word margin 83 := OwnerRead.wordAt b 83 (by omega)
  have amount : (s.readU16 (m+99) == 0) = (Wire.read margin.data 99 2 == 0) := by
    have eq : (s.readU16 (m+99)).toNat = Wire.read margin.data 99 2 := OwnerRead.read16 b 99 (by omega)
    apply Bool.eq_iff_iff.mpr
    rw [beq_iff_eq,beq_iff_eq,← UInt16.toNat_inj,eq];rfl
  have seq : s.readU64 (m+101) = word margin 101 := OwnerRead.wordAt b 101 (by omega)
  have epoch : s.readU64 (r+206) = word reg 206 := OwnerRead.wordAt a 206 (by omega)
  cases yes : Venue.Owner.clear margin
  · rw [yes,ite_eq_right (by decide)] at clear
    simp only [close,Bind.bind,SolanaM.bind,clear,apply,yes,Bool.false_and,Bool.false_eq_true,ite_false]
  rw [yes,ite_eq_left rfl] at clear
  simp only [close,Bind.bind,SolanaM.bind,clear,apply,yes,Bool.true_and,loadU64,rawLoadU64,
    loadU16,rawLoadU16,held,amount,SolanaM.require]
  by_cases enough : (word margin 83 == 0 && Wire.read margin.data 99 2 == 0) = true
  · simp only [enough,ite_true,SolanaM.pure,seq,increment,Transfer.next]
    by_cases aok : word margin 101 < Custody.largest
    · simp only [aok,ite_true,SolanaM.pure,epoch]
      by_cases bok : word reg 206 < Custody.largest
      · rw [ite_eq_left bok,ite_eq_left bok]; rfl
      · rw [ite_eq_right bok,ite_eq_right bok]; rfl
    · rw [ite_eq_right aok,ite_eq_right aok]; rfl
  · rw [ite_eq_right enough,ite_eq_right enough]; rfl

variable {s : SvmState} {r m : Ptr} {reg margin : Raw}
    (a : BytesAt s r reg.data) (b : BytesAt s m margin.data)
    (first : reg.data.length = 215) (second : margin.data.length = 1698)
    (apart : r.toNat + 215 ≤ m.toNat)
include a b first second apart

structure Effects (s t : SvmState) (r m : Ptr) (rr mm : Raw) : Prop where
  registration : BytesAt t r rr.data
  margin : BytesAt t m mm.data
  frame : ∀ x, ¬ inSpanNat r 215 x → ¬ inSpanNat m 1698 x → t.mem x = s.mem x
  silent : traceOf t = traceOf s

theorem written (seq epoch : UInt64) :
    Effects s (changed s r m seq epoch) r m
      {reg with data := put (write64 reg.data 206 epoch) 214 [0]}
      {margin with data := put (write64 margin.data 101 seq) 82 [1]} := by
  obtain ⟨hw,hl⟩ := OwnerRetire.write b second seq
  have stay := CreateStore.preserved hw a (.inr (by rw [first]; exact apart))
  have e := StoreImage.word stay 206 epoch (by omega)
  have el : (write64 reg.data 206 epoch).length = 215 :=
    (length64 _ _ _ (by omega)).trans first
  have f := StoreImage.byte e.data 214 0 (by omega)
  have fl := (overwrite (write64 reg.data 206 epoch) [0] 214 (by rw [el]; decide)).1
  have u := StoreImage.compose e f fl.symm
  have after := CreateStore.preserved u hw.data (.inl (by rw [fl,el]; exact apart))
  refine ⟨u.data,after,?_,u.quiet.trans hw.quiet⟩
  intro x nr nm
  exact (u.frame x (by rw [fl,el];exact nr)).trans (hw.frame x (by rw [hl];exact nm))

def Matches (s : SvmState) (r m : Ptr) (reg margin : Raw) : SvmStep Unit → Prop
  | .err code t => MakerExitRule.retire reg margin = none ∧
      (code = 6012 ∨ code = 6010) ∧ t = s
  | .ok _ t => ∃ rr mm, MakerExitRule.retire reg margin = some (rr,mm) ∧
      MakerExitFields.Closed reg margin rr mm ∧ Effects s t r m rr mm

theorem agrees (cap : Wire.read margin.data 150 4 ≤ 16) :
    Matches s r m reg margin (close r m s) := by
  rw [run a b first second cap]
  unfold apply
  split
  next good =>
    cases h : Transfer.next (word margin 101) with
    | none =>
      exact ⟨by simp [MakerExitRule.retire,guard,good,h],.inr rfl,rfl⟩
    | some seq =>
      cases k : Transfer.next (word reg 206) with
      | none =>
        exact ⟨by simp [MakerExitRule.retire,guard,good,h,k],.inr rfl,rfl⟩
      | some epoch =>
        have ok : MakerExitRule.retire reg margin =
            some ({reg with data := put (write64 reg.data 206 epoch) 214 [0]},
              {margin with data := put (write64 margin.data 101 seq) 82 [1]}) := by
          simp [MakerExitRule.retire,guard,good,h,k]
        exact ⟨_,_,ok,MakerExitFields.effect first second ok,
          written a b first second apart seq epoch⟩
  next no => exact ⟨by simp [MakerExitRule.retire,guard,no],.inl rfl,rfl⟩

end Program.MakerExitWrite
