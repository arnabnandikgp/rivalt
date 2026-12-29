import BankMarkFields

namespace Program.BankMarkAccepted
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open BankWire BankTable BankAuthority BankObservationRuntime BankBoundary
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {lookup lookup' : Derive} {keys keys' : Nat → Key}
    {m st a b f r d : Raw} {i j n k : Nat}
open BankSlices
open BankMarkFields

structure Facts (e : Env) (a r : Raw) : Prop where
  price : 0 < RiskWire.signed r.data 135 16 ∧ RiskWire.signed r.data 135 16 ≤ 10^15
  slot : read r.data 119 8 ≤ e.clock.slot ∧ e.clock.slot ≤ read r.data 119 8 + 4000
  time : 0 ≤ RiskWire.signed r.data 127 8 ∧ RiskWire.signed r.data 127 8 ≤ e.clock.time ∧
    e.clock.time ≤ RiskWire.signed r.data 127 8 + 600
  deadline : BankBoundary.deadline r = BankBoundary.deadline a
  clock : e.clock.time < 2^63
  size : r.data.length = 243
  index : RiskWire.signed r.data 181 16 = RiskWire.signed a.data 181 16
  epoch : word r 197 = word a 197

theorem facts (h : Runtime s p xs len e keys lookup) (route : BankObservationRoute.Route xs)
    (ok : Observe.entry p s = .ok () t) : Facts e (row s p xs 3) (row t p xs 3) := by
  obtain ⟨⟨rfl,sel,_,_,feed,price,current,_⟩,_,update,_⟩ := BankObservationComplete.accepted h route ok
  have b := BankObservationRequired.required h.serialized (by have := h.room;omega) sel ok
  have pub := published update feed.1.2.2.2.2.1
  have bounds := price.2.2.2
  have time := (Observation.fresh_iff ..).mp current.1
  have eq := update.other
  refine ⟨by rw [pub.price];exact ⟨bounds.1,bounds.2.1⟩,
    by rw [pub.slot];exact ⟨time.1,time.2.1⟩,by rw [pub.time];exact time.2.2,
    sameDeadline eq,?_,BankTable.size.trans b.records.risk.width,
    signed (eq 181 16 (by decide) (by decide) (by decide)),
    congrArg (fun part => UInt64.ofNat (decode part)) (eq 197 8 (by decide) (by decide) (by decide))⟩
  rw [← h.now,BitVec.toInt_eq_toNat_cond]
  have := s.unixTimestamp.toBitVec.isLt
  split <;> omega

end Program.BankMarkAccepted
