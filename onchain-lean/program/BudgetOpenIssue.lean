import BudgetOpenStart

namespace Program.BudgetOpenIssue
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (dataPtr keyPtr)
open CollectSequence (refused)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {env : Governance.Env} {msg : Bytes} {bump : UInt8} {rows rest out : List Row}

open BudgetOpenRule
variable {f : Fixed}

open BudgetOpenHeader (Slots)
variable {q : Slots}

open BudgetOpenRead (Parent Layout)

open FundChunk (Chunk)
variable {count : Ptr}

theorem payload (signed : BytesAt s ix msg) (wide : 18 ≤ msg.length) :
    BytesAt s (ix+8) ((msg.drop 8).take 10) := by
  have top := signed.fits
  refine ⟨?_,?_⟩
  · have eq : (ix+8).toNat = ix.toNat+8 := u64_add_ofNat_toNat_noWrap (k:=8) (by omega)
    rw [eq,List.length_take,List.length_drop]
    omega
  · intro j hj
    rw [List.length_take,List.length_drop] at hj
    rw [UInt64.add_assoc,show (8:Ptr) = UInt64.ofNat 8 by rfl,← UInt64.ofNat_add,
      signed.data _ (by omega)]
    simp only [List.getElem_take,List.getElem_drop]

theorem validate (signed : BytesAt s ix msg) (wide : 18 ≤ msg.length) :
    BudgetOpen.validate ix s = if allowed msg then .ok () s else .err 6011 s := by
  let c := BankCreateTerms.u64 msg 8
  let b := BankCreateTerms.u16 msg 16
  have two : b.toNat = read msg 16 2 := by
    rw [show b = UInt16.ofNat (read msg 16 2) by rfl,UInt16.toNat_ofNat',Nat.mod_eq_of_lt
      (show read msg 16 2 < 2^16 from OwnerDelegate.readBound ..)]
  have eight : c.toNat = read msg 8 8 := by
    rw [show c = UInt64.ofNat (read msg 8 8) by rfl,UInt64.toNat_ofNat',Nat.mod_eq_of_lt
      (show read msg 8 8 < 2^64 from OwnerDelegate.readBound ..)]
  have eq : (msg.drop 8).take 10 = BudgetOpenStore.terms c b := by
    apply List.append_cancel_left (as := msg.take 8)
    rw [BudgetOpenStore.terms,two,eight,← List.append_assoc,
      BankCreateTerms.extract _ _ _ (by omega),BankCreateTerms.extract _ _ _ (by omega)]
    rw [← List.take_add]
  have data := payload signed wide
  rw [eq] at data
  rw [BudgetOpenStore.step data]
  simp only [BudgetOpenStore.limits,allowed,eight,two,wide,true_and]

def write (q : Slots) (bump : UInt8) :=
  BudgetOpen.save q.y (keyPtr q.m) (q.ix+8) bump

theorem written (im : Parent s q.m f.market) (place : Layout q f)
    (zero : BytesAt s (dataPtr q.y) (List.replicate 76 0))
    (signed : BytesAt s q.ix msg) (wide : 18 ≤ msg.length) (bump : UInt8) :
    ∃ t, write q bump s = .ok () t ∧ Chunk s t (dataPtr q.y) 76 (created f msg bump) := by
  have last := place.last
  have prev := place.owner
  have target := place.target
  obtain ⟨_,mid,right⟩ := place.market
  have offset : (q.ix+8).toNat = q.ix.toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k:=8) (by have := signed.fits;omega)
  exact BudgetOpenStore.written zero im.key.bytes (payload signed wide)
    (by rw [List.length_take,List.length_drop];omega) (.inr (by omega)) (.inl (by omega)) bump

def finish (q : Slots) (len count : Ptr) (bump : UInt8) :=
  if count == 5 && len >= 18 then BudgetOpen.finish q.m q.y q.ix bump
  else CreateWire.stop q.z (count-5) len 18 3 0 0

theorem gate (signed : BytesAt s q.ix msg) (size : msg.length = len.toNat) :
    finish q len count bump s = .ok () t ↔
      count = 5 ∧ allowed msg ∧ write q bump s = .ok () t := by
  have width : len ≥ 18 ↔ 18 ≤ msg.length := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,size];rfl
  simp only [finish,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,width]
  split
  next fit =>
    rw [BudgetOpen.finish,bind_ok_iff,OwnerContext.one]
    simp only [validate signed fit.2]
    split
    next ok => rw [and_iff_right fit.1,and_iff_right ok];simp [write]
    next bad => rw [and_iff_right fit.1,iff_false_intro (not_and_of_not_left _ bad)];simp
  next no =>
    rw [iff_false_intro (BankCreateExtra.impossible _ _ _ _ _ _ _ _ _)]
    exact (iff_false_intro (fun ok => no ⟨ok.1,ok.2.1.1⟩)).symm

/-- A short Borsh tuple outranks excess accounts. With a complete
tuple, duplicate-writable or extra-account refusals precede both limits. -/
theorem failure (signed : BytesAt s q.ix msg) (size : msg.length = len.toNat)
    (bump : UInt8) (count : Ptr) :
    let out := finish q len count bump s
    (msg.length < 18 → out = .err Err.invalidInstructionData s) ∧
    (18 ≤ msg.length → count ≠ 5 → out = .err 2040 s ∨ out = .err 6000 s) ∧
    (18 ≤ msg.length → count = 5 → ¬ allowed msg → out = .err 6011 s) := by
  have width : len ≥ 18 ↔ 18 ≤ msg.length := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,size];rfl
  have stop := BankCreateStopCode.rejected q.z (count-5) len 18 3 0 0 s
  simp only [finish,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,width]
  refine ⟨?_,?_,?_⟩
  · intro narrow
    rw [ite_eq_right (fun ok => Nat.not_le.mpr narrow ok.2)]
    rcases stop with ⟨_,bad⟩|⟨w,_⟩
    · exact bad
    · exact (Nat.not_le.mpr narrow (width.mp w)).elim
  · intro wide extra
    rw [ite_eq_right (fun ok => extra ok.1)]
    rcases stop with ⟨short,_⟩|⟨_,bad⟩
    · exact (Nat.not_lt.mpr (UInt64.le_iff_toNat_le.mp (width.mpr wide)) (UInt64.lt_iff_toNat_lt.mp short)).elim
    · exact bad
  · intro wide exactCount invalid
    rw [ite_eq_left ⟨exactCount,wide⟩,BudgetOpen.finish,
      CollectSequence.refused (show BudgetOpen.validate q.ix s = .err 6011 s by
        rw [validate signed wide,ite_eq_right invalid])]

end Program.BudgetOpenIssue
