import BankReleaseSite

namespace Program.BankReleaseLookup
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open GovernCheck BankReleaseWire
variable {e : Governance.Env} {b : ReleaseRoute.Slots}

open BankReleaseTable
variable {a : Accounts}

open BankReleaseAdmission BankReleaseAuthority

open BankReleasePrefix
open BankWithdrawalTable (segment)
open BankWithdrawalSlot
variable {m : Nat} {ctx count cursor : Ptr}

open BankReleaseWitness BankReleaseAllocate

open BankReleaseBoot
variable {q : Ptr} {ip : Raw} {addr : RiskWire.Keys}

open BankReleaseWindow
variable {c : CashAccounts.Context} {tail : List Raw} {v : Portfolio.Row}

open BankReleaseSite
variable {name : Key} {raw : Raw}
theorem index (h : BankAlias.Canonical xs keys) (distinct : BankAlias.Distinct keys xs.length)
    (hit : RiskWire.lookup (witnesses s p xs) name = some raw) :
    ∃ j, 7 ≤ j ∧ j < xs.length ∧ keys j = name ∧ BankTable.record s p xs j = raw := by
  obtain ⟨mem,eq⟩ := RiskWire.lookup_bound hit
  obtain ⟨j,hj,rfl⟩ := List.mem_map.mp mem
  obtain ⟨k,hk,rfl⟩ := List.mem_range'.mp hj
  simp only [Nat.one_mul] at eq ⊢
  have hi : 7+k < xs.length := by omega
  exact ⟨7+k,by omega,hi,(h.named _ hi ((BankAlias.distinct h).mpr distinct _ hi)).symm.trans eq,rfl⟩

def Width (xs : List SerializedAccSpec) (keys : Nat → Key) (name : Key) (n : Nat) :=
  ∀ j, 7 ≤ j → j < xs.length → keys j = name → (descriptor xs j).dataLen.toNat = n

theorem width (h : BankAlias.Canonical xs keys) (distinct : BankAlias.Distinct keys xs.length)
    (sz : Width xs keys name m) (hit : RiskWire.lookup (witnesses s p xs) name = some raw) :
    raw.data.length = m := by
  obtain ⟨j,lo,hi,same,rfl⟩ := index h distinct hit
  exact BankTable.size.trans (sz _ lo hi same)

structure Header (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (keys : Nat → Key)
    (addr : RiskWire.Keys) : Prop where
  state : Width xs keys addr.state 51
  risk : Width xs keys addr.risk 243
  flag : ∀ j, 7 ≤ j → j < xs.length → keys j = addr.risk →
    byte (BankTable.record s p xs j) 242 ≤ 1
  settlement : Width xs keys addr.settlement 88


def source (a : Accounts) : CashAccounts.Context :=
  CashDecoded.context ⟨a.owner,a.domain,a.margin,a.ledger,a.domain,a.domain,a.domain,a.domain,a.domain⟩

def directory (addr : RiskWire.Keys) : RiskWire.Directory := fun _ _ => some addr

def load (e : Governance.Env) (a : Accounts) (tail : List Raw) (addr : RiskWire.Keys) :=
  RiskWire.load e.runtime e.clock a.domain.account.key tail addr
    (UInt32.ofNat (Wire.read a.pos.data 53 4)) (Venue.Release.leg a.pos)

theorem same (svc : Services s p xs len e keys) (ready : Ready s p xs len e keys) :
    CollectSlot.Good e (directory addr) (source (rows s p xs)) (book s p xs) (witnesses s p xs) 0 v ↔
      load e (rows s p xs) (witnesses s p xs) addr = some v ∧ Portfolio.valid v = true := by
  obtain ⟨market,leg⟩ := BankReleaseSite.projection svc ready
  rw [CollectSlot.Good,Cross.inputs,market,leg]
  rfl

theorem mapping (canon : BankAlias.Canonical xs keys) (distinct : BankAlias.Distinct keys xs.length)
    (hdr : Header s p xs keys addr)
    (answers : CollectSequence.Addresses t ctx (pp p xs+53) addr) :
    CollectSlot.Mapping t ctx (origin (pp p xs)) (source (rows s p xs)) (book s p xs)
      (witnesses s p xs) (directory addr) 0 addr := by
  refine ⟨rfl,by rw [BankReleaseWindow.slot];exact answers,fun _ hit => width canon distinct hdr.state hit,?_⟩
  intro a hit
  refine ⟨width canon distinct hdr.risk hit,?_⟩
  obtain ⟨j,lo,hi,eq,rfl⟩ := index canon distinct hit
  exact hdr.flag _ lo hi eq

end Program.BankReleaseLookup
