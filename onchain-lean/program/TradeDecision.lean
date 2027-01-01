import TradePolicy

namespace Program.TradeDecision
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankActivationClock (response)
open TradePolicy (profile current)
open BankActivationLimit (bounds)
variable {s t : SvmState} {p d slot now : Ptr} {st a : Raw}

def outcome (st a : Raw) (slot : Nat) (now : Int) : Option Ptr :=
  (profile st a).or ((current a slot now).or (bounds a))

def Valid (st a : Raw) (slot : Nat) (now : Int) :=
  byte a 8 = 7 ∧ (byte a 10 = 1 ∨ byte a 10 = 2) ∧
  0 < word a 230 ∧ word a 169 = word st 42 ∧
  RouteRule.Recent (Wire.read a.data 119 8) slot (word a 127).toBitVec.toInt now ∧
  now < (word a 205).toBitVec.toInt ∧ byte a 213 ≤ 2 ∧ 0 < word a 214 ∧
  (byte a 213 = 0 ∨ 0 < word a 222) ∧ ActivateBounds.Valid a

theorem pass {P : Prop} [Decidable P] {e : Option Ptr} {code : Ptr} :
    (if P then e else some code) = none ↔ P ∧ e = none := by
  by_cases h : P <;> simp [h]

theorem price (a : Raw) : bounds a = none ↔ ActivateBounds.Valid a := by
  simp only [bounds,ActivateBounds.Valid,pass,and_true]
  refine ⟨fun h => h.2, fun h => ⟨?_,h⟩⟩
  have lo := h.1
  have hi := h.2.1
  omega

theorem valid : outcome st a slot.toNat now.toBitVec.toInt = none ↔
    Valid st a slot.toNat now.toBitVec.toInt := by
  simp only [outcome,Option.or_eq_none_iff,price,profile,current,Valid,pass,and_true,and_assoc,RouteRule.Recent]


variable (state : BytesAt s p st.data) (sl : st.data.length = 51)
    (im : BytesAt s d a.data) (sz : a.data.length = 243)
include state sl im sz

theorem result : TradeSnapshot.verify p d slot now s =
    response s (outcome st a slot.toNat now.toBitVec.toInt) := by
  have limits : TradeSnapshot.limits d s = response s (bounds a) :=
    BankActivationLimit.limits im sz
  simp only [TradeSnapshot.verify,Bind.bind,SolanaM.bind,
    TradePolicy.revision state sl im sz,outcome]
  cases profile st a with
  | some => rfl
  | none =>
    simp only [response,TradePolicy.window im sz]
    cases current a slot.toNat now.toBitVec.toInt with
    | some => rfl
    | none => exact limits

theorem accepted : TradeSnapshot.verify p d slot now s = .ok () t ↔
    Valid st a slot.toNat now.toBitVec.toInt ∧ t = s := by
  rw [result state sl im sz,← valid]
  cases outcome st a slot.toNat now.toBitVec.toInt <;> simp [response,eq_comm]

theorem refused {code : Ptr} : TradeSnapshot.verify p d slot now s = .err code t ↔
    outcome st a slot.toNat now.toBitVec.toInt = some code ∧ t = s := by
  rw [result state sl im sz]
  cases outcome st a slot.toNat now.toBitVec.toInt <;> simp [response,eq_comm]

end Program.TradeDecision
