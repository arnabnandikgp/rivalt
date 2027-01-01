import MakerReadback

namespace Program.MakerFields
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
variable {s t u post : SvmState} {p book acc actor ix clk : Ptr} {e : MakerRule.Env}
    {q : Terms} {a b who : Raw} {msg : Bytes} {epoch prev anchor slot time code : Ptr}
open MakerDynamic
open GovernInput GovernCheck
variable {pid len count : Ptr} {xs : List SerializedAccSpec} {keys : Nat → Key}
open BankWire MakerGuard MakerRoute MakerWire
open BankTable (descriptor)
variable (h : Context s p xs len e keys)
open MakerEntered MakerSigned

/-- A successful publication keeps the identity bytes and all extra
storage, advances the versioned sequence once and records the bank clock. -/
def Changed (e : MakerRule.Env) (b a out : Raw) (msg : Bytes) :=
  out.data.length = a.data.length ∧ out.data.take 42 = a.data.take 42 ∧
  out.data.drop 82 = a.data.drop 82 ∧
  Wire.read out.data 42 8 = Wire.read b.data 182 8 ∧
  Wire.read out.data 50 8 = Wire.read a.data 50 8 + 1 ∧
  Wire.read out.data 58 8 = Wire.read msg 24 8 ∧
  1 ≤ Wire.read out.data 58 8 ∧ Wire.read out.data 58 8 ≤ 1000000 ∧
  Wire.read out.data 66 8 = e.slot.toNat ∧
  (Wire.read out.data 74 8 : Int) = e.unix

theorem atWord {xs : Bytes} {i x : Nat} (pre rest : Bytes)
    (widthEq : pre.length = i) (eq : xs = pre ++ (encode 8 x ++ rest)) (fits : x < 2^64) :
    Wire.read xs i 8 = x := by
  rw [eq,Wire.read,List.drop_left' widthEq,List.take_left' (width 8 x),roundTrip _ _ fits]

theorem fields (room : 82 ≤ a.data.length) (valid : current e (terms msg) b a = true) :
    Changed e b a (revised e (terms msg) a) msg := by
  simp only [current,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq] at valid
  obtain ⟨⟨⟨⟨⟨⟨ep,pr⟩,seq⟩,nonneg⟩,limit⟩,lo⟩,hi⟩ := valid
  obtain ⟨len,head,_,tail⟩ := stored e (terms msg) a room
  let epoch := encode 8 (terms msg).epoch
  let next := encode 8 ((terms msg).previous+1)
  let anchor := encode 8 (terms msg).anchor
  let slot := encode 8 e.slot.toNat
  let time := encode 8 e.unix.toNat
  let xs := (revised e (terms msg) a).data
  let pre := a.data.take 42
  let rest := a.data.drop 82
  have eq : xs = pre ++ (epoch ++ (next ++ (anchor ++ (slot ++ (time ++ rest))))) := by
    simp only [xs,revised,body,put,List.append_assoc,List.length_append,width]
    rfl
  have size : pre.length = 42 := by simp [pre,Nat.min_eq_left (by omega : 42 ≤ a.data.length)]
  have ew : epoch.length = 8 := width ..
  have nw : next.length = 8 := width ..
  have aw : anchor.length = 8 := width ..
  have sw : slot.length = 8 := width ..
  have first : Wire.read xs 42 8 = (terms msg).epoch :=
    atWord pre _ size eq (by rw [ep];exact OwnerDelegate.readBound _ _ _)
  rw [← List.append_assoc] at eq
  have second : Wire.read xs 50 8 = (terms msg).previous+1 :=
    atWord (pre ++ epoch) _ (by simp [size,ew]) eq (by omega)
  rw [← List.append_assoc] at eq
  have third : Wire.read xs 58 8 = (terms msg).anchor :=
    atWord (pre ++ epoch ++ next) _ (by simp [size,ew,nw]) eq (by omega)
  rw [← List.append_assoc] at eq
  have fourth : Wire.read xs 66 8 = e.slot.toNat :=
    atWord (pre ++ epoch ++ next ++ anchor) _ (by simp [size,ew,nw,aw]) eq e.slot.toNat_lt
  rw [← List.append_assoc] at eq
  have fifth : Wire.read xs 74 8 = e.unix.toNat :=
    atWord (pre ++ epoch ++ next ++ anchor ++ slot) _ (by simp [size,ew,nw,aw,sw]) eq (by omega)
  exact ⟨len,head,tail,first.trans ep,second.trans (congrArg (·+1) pr),third,third.symm ▸ lo,
    third.symm ▸ hi,fourth,(congrArg Int.ofNat fifth).trans (Int.toNat_of_nonneg nonneg)⟩

end Program.MakerFields
