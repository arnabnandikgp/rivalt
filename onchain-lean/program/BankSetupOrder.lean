import BankRiskCodes

namespace Program.BankSetupOrder
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open BankWire BankSetupWire BankSetupTable ObserveRiskRoute BankSetupRisk
open CreateBank BankRiskBank
variable {keys : Nat → Key} {oracle : Key} {lookup : Derive}
open ObserveSetup
variable {w v : SvmState} {b : UInt8} {n : Ptr} {fits : Bool}

/- Derive the prefix at which invalid data becomes visible. No
transaction success or canonical trailing account layout is required. -/
def start (x : Slots) := Observe.openRisk x.g x.d x.m x.dst x.sys x.pid

theorem returned {x : Slots} (op : opened t w x b) : start x t = .ok b w := by
  obtain ⟨fresh,u,found,call⟩ := op
  rw [start,openedRisk]
  simp only [Bind.bind,SolanaM.bind,fresh,setupStep,found,Pure.pure,SolanaM.pure,call]

def riskTail (x : Slots) (count len : Ptr) : SolanaM Unit := do
  auth x
  let limit ← if len >= 10 then loadU16 x.msg 8 else pure 0
  let k ← start x
  SolanaM.require (len >= 10) Err.invalidInstructionData
  if count == 7 then Observe.saveRisk x.d x.m x.st x.dst limit k else extra x.sys false

variable (h : BankObserved.Input s p xs len)
include h

theorem risk (sel : (message s p xs len).take 8 = riskTag) (many : 7 ≤ xs.length) :
    ObserveSetup.entry p s = riskTail (slots p xs len) (UInt64.ofNat xs.length) len s := by
  rw [BankSetupWire.risk h sel]
  unfold ObserveSetup.risk
  rw [SetupDispatch.advance _ (h.wire.parse7_valid many)]
  simp only [riskTail,auth,ObserveAccess.authorize,GovernRole.assoc]
  rfl

theorem short (sel : (message s p xs len).take 8 = riskTag) (many : 7 ≤ xs.length)
    (bad : len < 10) (yes : auth (slots p xs len) s = .ok () t)
    (op : opened t w (slots p xs len) b) :
    ObserveSetup.entry p s = .err Err.invalidInstructionData w ∧
    OwnerReceipt.visible s (ObserveSetup.entry p s) = s := by
  have eq : ObserveSetup.entry p s = .err Err.invalidInstructionData w := by
    rw [risk h sel many,riskTail]
    simp only [ge_iff_le,UInt64.not_le.mpr bad,ite_false,Bind.bind,SolanaM.bind,yes,
      Pure.pure,SolanaM.pure,returned op,SolanaM.require,decide_false]
    rfl
  exact ⟨eq,by rw [eq];rfl⟩

theorem surplus (sel : (message s p xs len).take 8 = riskTag) (many : 7 < xs.length)
    (wide : 10 ≤ len) (yes : auth (slots p xs len) s = .ok () t)
    (op : opened t w (slots p xs len) b) :
    ObserveSetup.entry p s = extra (accPtr p xs 6) false w := by
  have bad : UInt64.ofNat xs.length ≠ 7 := by
    intro eq
    have sz := congrArg UInt64.toNat eq
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt h.wire.lenLt64] at sz
    exact (Nat.ne_of_gt many) sz
  rw [risk h sel (Nat.le_of_lt many),riskTail]
  simp only [ge_iff_le,wide,ite_true,Bind.bind,SolanaM.bind,yes,loadU16,rawLoadU16,
    returned op,SolanaM.require,decide_true,SolanaM.pure,beq_iff_eq,bad,ite_false]
  rfl

open ObserveFundBank

def fundTail (x : ObserveFundBank.Slots) (count n : Ptr) (fits : Bool) : SolanaM Unit := do
  ObserveFundRoute.auth x
  fund x
  accumulator x
  ObserveFundRoute.risk x
  SolanaM.require fits Err.invalidInstructionData
  if count == 9 then ObserveFundFinish.issue x n else extra x.sys true

theorem funding (sel : (message s p xs len).take 8 = fundTag) (many : 9 ≤ xs.length)
    (decoded : terms (OwnerPair.message p xs) len s = .ok (fits,n) s) :
    ObserveSetup.entry p s =
      fundTail (ObserveFundRoute.slots p xs len) (UInt64.ofNat xs.length) n fits s := by
  rw [BankSetupWire.funding h sel]
  unfold ObserveSetup.funding
  rw [SetupDispatch.advance _ (ConstructiveCpiFwd.parse9_valid h.wire many)]
  dsimp only
  rw [SetupDispatch.advance _ decoded]
  simp only [fundTail,ObserveFundRoute.auth,ObserveAccess.authorize,GovernRole.assoc]
  rfl

theorem truncated (sel : (message s p xs len).take 8 = fundTag) (many : 9 ≤ xs.length)
    (decoded : terms (OwnerPair.message p xs) len s = .ok (false,n) s)
    (yes : ObserveFundRoute.auth (ObserveFundRoute.slots p xs len) s = .ok () t)
    (both : Both t u (ObserveFundRoute.slots p xs len))
    (snap : ObserveFundRoute.risk (ObserveFundRoute.slots p xs len) u = .ok () v) :
    ObserveSetup.entry p s = .err Err.invalidInstructionData v ∧
    OwnerReceipt.visible s (ObserveSetup.entry p s) = s := by
  obtain ⟨w,first,second⟩ := both
  have eq : ObserveSetup.entry p s = .err Err.invalidInstructionData v := by
    rw [funding h sel many decoded,fundTail]
    simp only [Bind.bind,SolanaM.bind,yes,first,second,snap]
    rfl
  exact ⟨eq,by rw [eq];rfl⟩

theorem excess (sel : (message s p xs len).take 8 = fundTag) (many : 9 < xs.length)
    (decoded : terms (OwnerPair.message p xs) len s = .ok (true,n) s)
    (yes : ObserveFundRoute.auth (ObserveFundRoute.slots p xs len) s = .ok () t)
    (both : Both t u (ObserveFundRoute.slots p xs len))
    (snap : ObserveFundRoute.risk (ObserveFundRoute.slots p xs len) u = .ok () v) :
    ObserveSetup.entry p s = extra (accPtr p xs 8) true v := by
  obtain ⟨w,first,second⟩ := both
  have bad : UInt64.ofNat xs.length ≠ 9 := by
    intro eq
    have sz := congrArg UInt64.toNat eq
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt h.wire.lenLt64] at sz
    exact (Nat.ne_of_gt many) sz
  rw [funding h sel (Nat.le_of_lt many) decoded,fundTail]
  simp only [Bind.bind,SolanaM.bind,yes,first,second,snap,SolanaM.require,ite_true,SolanaM.pure,
    beq_iff_eq,bad,ite_false]
  rfl

end Program.BankSetupOrder
