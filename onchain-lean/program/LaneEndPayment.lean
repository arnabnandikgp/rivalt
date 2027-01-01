import LaneEndPaid

namespace Program.LaneEndPayment
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire LaneEndCredit
variable {s t : SvmState} {m l amount : Ptr} {ma cash : Raw}

open LaneEndLedger LaneEndDebit LaneEndPaid

def permitted (ma cash : Raw) (n : Nat) :=
  (∃ y, pay (ledger cash) n = some y) ∧ read ma.data 83 8 + n ≤ limit

theorem characterize (cash ma : Raw) (n : Nat) (pos : 0 < n) :
    permitted ma cash n ↔
      (total (ledger cash) ≤ limit ∧ n ≤ (ledger cash).settlement) ∧
      (ledger cash).sequence + 1 < 2^64 ∧ read ma.data 83 8 + n ≤ limit := by
  simp only [permitted,LaneEndCredit.decision,Nat.ne_of_gt pos,false_and,false_or,pos,true_and]
  grind

def Receipt (s : SvmState) (m l : Ptr) (ma cash : Raw) (n : Nat) : SvmStep Unit → Prop
  | .ok _ post => read ma.data 83 8 + n ≤ limit ∧
      ∃ y, pay (ledger cash) n = some y ∧ Effect s post m l ma cash n y ∧
        total y = total (ledger cash) ∧ y.fees = (ledger cash).fees
  | .err c post => ¬permitted ma cash n ∧ (c = 6013 ∨ c = 6010) ∧ traceOf post = traceOf s ∧
      OwnerReceipt.visible s (.err c post) = s

variable (h : Layout s m l ma cash) (pos : 0 < amount.toNat)
include h pos

theorem receipt :
    Receipt s m l ma cash amount.toNat (LaneEndPay.credit m l amount s) := by
  rw [run h,predict]
  split
  · rename_i funded
    split
    · rename_i room
      split
      · rename_i bound
        obtain ⟨⟨y,paid⟩,_⟩ := (characterize cash ma _ pos).mpr ⟨funded,room,bound⟩
        have same := conserved paid
        exact ⟨bound,y,paid,both h pos paid bound,same.1,same.2.1⟩
      · rename_i bad
        exact ⟨fun ok => bad ok.2,.inr rfl,rfl,rfl⟩
    · rename_i bad
      exact ⟨fun ok => bad ((characterize cash ma _ pos).mp ok).2.1,.inr rfl,rfl,rfl⟩
  · rename_i bad
    exact ⟨fun ok => bad ((characterize cash ma _ pos).mp ok).1,.inl rfl,rfl,rfl⟩

theorem decision :
    (∃ post, LaneEndPay.credit m l amount s = .ok () post) ↔ permitted ma cash amount.toNat := by
  have r := receipt h pos
  cases out : LaneEndPay.credit m l amount s with
  | ok v post =>
    rw [out,Receipt] at r
    obtain ⟨bound,y,paid,_⟩ := r
    exact ⟨fun _ => ⟨⟨y,paid⟩,bound⟩,fun _ => ⟨post,by cases v;rfl⟩⟩
  | err c post =>
    rw [out,Receipt] at r
    simp [r.1]

theorem refused :
    ¬permitted ma cash amount.toNat ↔
      ∃ c post, LaneEndPay.credit m l amount s = .err c post ∧ traceOf post = traceOf s ∧
        OwnerReceipt.visible s (.err c post) = s := by
  have r := receipt h pos
  cases out : LaneEndPay.credit m l amount s with
  | ok v post =>
    rw [out,Receipt] at r
    obtain ⟨bound,y,paid,_⟩ := r
    have allowed : permitted ma cash amount.toNat := ⟨⟨y,paid⟩,bound⟩
    simp [allowed]
  | err c post =>
    rw [out,Receipt] at r
    exact ⟨fun _ => ⟨c,post,rfl,r.2.2⟩,fun _ => r.1⟩

end Program.LaneEndPayment
