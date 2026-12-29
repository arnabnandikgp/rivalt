import BankObservationTime

namespace Program.BankObservationResult
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open BankWire BankTable BankAuthority BankActivationClock BankActivationResult
variable {s t u v : SvmState} {p q len mp sp ap feed clock code : Ptr}
    {xs : List SerializedAccSpec} {e : Env} {lookup : Derive} {keys : Nat → Key}
    {c : RiskWire.Clock} {m st a b f d : Raw}
open BankObservationPrice
open BankObservationTime

def approval (c : RiskWire.Clock) (m st a f : Raw) :=
  (price m a f).or ((publication c a f).or (sequence st a f))

def increment (a : Raw) : Option Ptr :=
  if (word a 230).toNat+1 < 2^64 then none else some 6010

def expected (c : RiskWire.Clock) (m st a f : Raw) :=
  (approval c m st a f).or (increment a)

theorem approve (h : ObserveApprove.Inputs s mp sp ap feed clock m st a f c) :
    Observe.approve mp sp ap feed clock s = response s (approval c m st a f) := by
  rw [ObserveApprove.parts]
  have first := checked h.oracle h.snap h.market h.fs h.sz h.ms
  simp only [Bind.bind,SolanaM.bind,first,approval]
  cases price m a f with
  | some => rfl
  | none =>
    simp only [response,time h]
    cases publication c a f with
    | some => rfl
    | none => exact source h

theorem publish (h : ObserveApprove.Inputs s mp sp ap feed clock m st a f c)
    (key : BytesAt s (AccountView.keyPtr feed) (asBytes f.account.key))
    (layout : ObserveWrite.Layout mp sp ap feed) (id : field a 75 4 = field m 42 4)
    (above : s.stackSp.toNat ≤ clock.toNat) (bound : clock.toNat+40 ≤ ap.toNat)
    (room : 184 ≤ s.stackSp.toNat) :
    outcome (ObservePublish.publish mp sp ap feed clock s) = increment a := by
  cases step : Transfer.next (word a 230) with
  | none =>
    have old : s.readU64 (ap+230) = word a 230 := OwnerRead.wordAt h.snap 230 (by rw [h.sz];decide)
    simp only [ObservePublish.publish,Bind.bind,SolanaM.bind,OwnerProof.bumpStep,old,step,increment,
      full.mp step,ite_false]
    rfl
  | some seq =>
    obtain ⟨_,ok,_⟩ := ObservePublish.written h key layout id above bound room step
    rw [ok,increment,ite_eq_left ((BankActivate.successor _).mp ⟨seq,Transfer.next_iff.mp step⟩)]
    rfl

end Program.BankObservationResult
