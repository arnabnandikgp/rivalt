import BankWithdrawalLookup

namespace Program.BankWithdrawalMaps
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankCashWire
variable {n cursor : Ptr}
open BankCashShape BankCashView
open CashEntry CashPlan
variable {b : Balances}
open BankCashAdmission CashEffects
open BankCashTerms
open CashRoute
variable {a : Raw} {count : Ptr}
variable {z : UInt8} {m : Nat}
open BankWithdrawalCursor
open BankCashMarkers
open scoped Classical
open CollectSearch
variable {bs : List Raw}
open BankWithdrawalTable
variable {e : Governance.Env} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}

open BankWithdrawalBook CollectBefore CollectSlot
variable {key : Key} {addr : RiskWire.Keys}
open BankWithdrawalLookup CollectPrefix CollectSequence
variable {v : SvmState} {bb : CollectRows.Book}

/- A directory and an address service, without assuming the account
search or preparation succeeds. The widths apply only to present keys. -/
structure Service (s : SvmState) (x : Slots) (b : CollectRows.Book) : Prop where
  directory : ∀ i, i < positions b →
    b.dir b.c.domainId (RiskWire.marketAt b.m i) = some (b.keys i)
  derive : ∀ t, CollectBoot.Started s t x b → ∀ i, i < positions b →
    ∀ u, Built b t i u → Addresses u b.ctx (CollectSerialized.slot b.p i) (b.keys i)

def Headers (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (keys : Nat → Key)
    (b : CollectRows.Book) :=
  ∀ i, i < positions b → Header s p xs keys (b.keys i)

theorem maps (h : BankAlias.Canonical xs keys) (valid : Witness xs)
    (tail : bb.xs = tailRows s p xs) (hdr : Headers s p xs keys bb)
    (svc : Service t x bb) (start : CollectBoot.Started t u x bb)
    (idx : i < positions bb) (built : Built bb u i v) :
    Mapping v bb.ctx bb.p bb.c bb.m bb.xs bb.dir i (bb.keys i) := by
  rw [tail]
  have f := hdr i idx
  refine ⟨svc.directory i idx,svc.derive _ start i idx _ built,
    fun _ hit => BankWithdrawalLookup.width h valid f.state hit,?_⟩
  intro a hit
  refine ⟨BankWithdrawalLookup.width h valid f.risk hit,?_⟩
  obtain ⟨j,lo,hi,same,rfl⟩ := BankWithdrawalLookup.index h valid hit
  exact f.flag _ lo hi same

theorem occupied (h : Profile s p xs len e.runtime keys true) (valid : Witness xs)
    (fit : 9 ≤ xs.length ∧ xs.length ≤ 73)
    (clock : s.slot.toNat = e.clock.slot) (time : s.unixTimestamp.toBitVec.toInt = e.clock.time)
    (space : BankWithdrawalSpace.scratch ≤ s.stackSp.toNat)
    (pre : inspect (layout p xs len) s = .ok () t)
    (idle : BankWithdrawalStart.idle (dataRows s p xs).m)
    (busy : ¬ Clear (dataRows s p xs).m)
    (hdr : Headers s p xs keys (book s t p xs len e dir map))
    (svc : Service t (layout p xs len) (book s t p xs len e dir map)) :
    Occupied t (layout p xs len) (book s t p xs len e dir map) (UInt64.ofNat xs.length) := by
  unfold BankWithdrawalSpace.scratch at space
  refine ⟨BankWithdrawalBook.inputs h valid fit clock time (by omega) pre,idle,busy,?_⟩
  exact fun _ st _ idx _ built => maps h.canonical valid rfl hdr svc st idx built

end Program.BankWithdrawalMaps
