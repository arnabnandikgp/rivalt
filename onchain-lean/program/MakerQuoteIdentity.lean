import MakerQuoteCalculate

namespace Program.MakerQuoteIdentity
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerInitRule (part)
open FundReportInput (key32)
variable {s : SvmState} {p a ix : Ptr} {b r : Raw} {msg : Bytes}

theorem same (xs ys : Bytes) (i k n : Nat) (u : i+n ≤ xs.length) (v : k+n ≤ ys.length) :
    part xs i n = part ys k n ↔ Wire.read xs i n = Wire.read ys k n := by
  have x := (Output.recover (part xs i n)).2
  have y := (Output.recover (part ys k n)).2
  rw [show (part xs i n).length = n by simp [part];omega] at x
  rw [show (part ys k n).length = n by simp [part];omega] at y
  constructor
  · exact fun eq => congrArg Wire.decode eq
  · intro eq
    change Wire.decode (part xs i n) = Wire.decode (part ys k n) at eq
    rw [eq,y] at x
    exact x.symm

theorem split (xs ys : Bytes) (i k n : Nat)
    (u : i+32 ≤ xs.length) (v : k+32 ≤ ys.length) :
    part xs i (32+n) = part ys k (32+n) ↔
    key32 xs i = key32 ys k ∧ part xs (i+32) n = part ys (k+32) n := by
  rw [← BitVec.toNat_inj,FundReportInput.recover,FundReportInput.recover,← same xs ys i k 32 u v]
  unfold part
  rw [List.take_add,List.take_add (l := ys.drop k),List.drop_drop,List.drop_drop]
  constructor
  · intro eq;exact List.append_inj eq (by simp;omega)
  · rintro ⟨a,b⟩;rw [a,b]

theorem fields (width : 142 ≤ msg.length) (size : 619 ≤ b.data.length) :
    MakerQuoteRule.identity msg b = true ↔
    Wire.read msg 8 1 = 1 ∧ key32 msg 9 = key32 b.data 42 ∧
    key32 msg 41 = key32 b.data 74 ∧ key32 msg 73 = key32 b.data 106 ∧
    Wire.read msg 105 4 = Wire.read b.data 138 4 := by
  simp only [MakerQuoteRule.identity,Bool.and_eq_true,beq_iff_eq]
  erw [split msg b.data 9 42 68 (by omega) (by omega),
    split msg b.data 41 74 36 (by omega) (by omega),
    split msg b.data 73 106 4 (by omega) (by omega),same msg b.data 105 138 4 (by omega) (by omega)]

theorem check {xs ys : Bytes} {u v : Ptr} (left : BytesAt s u xs) (right : BytesAt s v ys)
    (i k : Nat) (x : i+32 ≤ xs.length) (y : k+32 ≤ ys.length) :
    requireKeyEq (u+UInt64.ofNat i) (v+UInt64.ofNat k) 6001 s =
      if key32 xs i == key32 ys k then .ok () s else .err 6001 s := by
  rw [requireKeyEq,MakerClock.bind (FundReportInput.same
    (FundReportInput.source left i x) (FundReportInput.source right k y))]
  cases key32 xs i == key32 ys k <;> rfl

end Program.MakerQuoteIdentity
