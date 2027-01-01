import FirmEnrollOpen

namespace Program.FirmEnrollBank
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open BankSetupSearch (base Scratch)
open CreateSingle (Opened Mapping Permitted)
open CreateBank (Allocated cost funds)
variable {s t u v w post args : SvmState} {p g o q a b c y pid ix len count : Ptr}
  {gov owner cfg reg cap book sys out : Raw} {e : FirmRule.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key} {bump : UInt8}
open FirmEnrollRoute
variable {env : Governance.Env}
open FirmEnrollPay FirmEnrollOpen
variable {addr : List Bytes → Option Key}
open BankSetupMap (Service Call)

abbrev dest (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 5
abbrev payer (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 1
abbrev lane (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 4
abbrev system (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 6
abbrev program := OwnerPair.program
abbrev rt := FirmEnrollOpen.runtime

abbrev allocating (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (k : UInt8) :=
  Opened s (argsOf s (lane p xs)) t (payer p xs) (dest p xs) (system p xs) (program p xs len)
    (base s) 2 1750 k

abbrev acct (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  [row s p xs 0,row s p xs 1,row s p xs 2,row s p xs 3,row s p xs 4,row s p xs 5,row s p xs 6]

abbrev balances (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  [funds s (accPtr p xs 0),funds s (payer p xs),funds s (accPtr p xs 2),
    funds s (accPtr p xs 3),funds s (lane p xs),funds s (dest p xs),funds s (system p xs)]

abbrev request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (env : Governance.Env) (addr : List Bytes → Option Key) :=
  FirmWriteRule.prepare (rt s env addr) (acct s p xs) (balances s p xs)

def Front (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : FirmRule.Env) :=
  (row s p xs 0).signer = true ∧ (row s p xs 1).signer = true ∧
    (row s p xs 1).account.writable = true ∧
    FirmWriteRule.record e (row s p xs 2) 42 FirmWriteRule.cfgTag = true ∧
    FirmWriteRule.records e (row s p xs 3) (row s p xs 4) = true

structure Context (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (env : Governance.Env) (addr : List Bytes → Option Key) (keys : Nat → Key) : Prop where
  input : BankObserved.Input s p xs len
  serial : BankAlias.Canonical xs keys
  distinct : BankAlias.Distinct keys xs.length
  pid : BankWire.program s p xs len = env.runtime.clearing
  lookup : 7 ≤ xs.length → Select s p len xs →
    Service s (argsOf s (lane p xs)) (payer p xs) (dest p xs) (system p xs) (program p xs len)
      2 1750 env (row s p xs 1) (row s p xs 5) (row s p xs 6)
      (FirmWriteRule.firmSeeds (row s p xs 4))
  credit : 7 ≤ xs.length → Select s p len xs →
    Credit s (payer p xs) (lane p xs) (dest p xs) (system p xs) (program p xs len) (row s p xs 5)
  call : 7 ≤ xs.length → Select s p len xs → ∀ t k, allocating s t p xs len k →
    Call s t (payer p xs) (dest p xs) 1750 ∧ 328 < t.stackSp.toNat ∧ t.stackSp.toNat % 8 = 0 ∧
      t.slot = s.slot ∧ t.unixTimestamp = s.unixTimestamp
  protocol : 7 ≤ xs.length → Select s p len xs → ∀ t k u, allocating s t p xs len k →
    start p xs k t = .ok () u → GovernLookup.protocolResult u (accPtr p xs 2) (program p xs len) =
      addr [[99,102,103],[byte (row s p xs 2) 9]]
  role : 7 ≤ xs.length → Select s p len xs → ∀ t k u v, allocating s t p xs len k →
    start p xs k t = .ok () u →
    FirmEnroll.protocol (accPtr p xs 0) (accPtr p xs 2) (program p xs len) u = .ok () v →
    FirmPermit.Service v (payer p xs) (accPtr p xs 3) (lane p xs) (program p xs len)
      (row s p xs 3) (row s p xs 4) (rt s env addr).env

variable (h : Context s p xs len env addr keys) (many : 7 ≤ xs.length)
include h

theorem table : BankTable.Table s p xs len :=
  ⟨h.input.wire,h.input.low,(BankAlias.distinct h.serial).mpr h.distinct⟩

theorem image {i : Nat} (hi : i < xs.length) :
    MakerHeader.Image s (accPtr p xs i) (row s p xs i) := by
  have im := BankTable.slot (table h) hi
  exact ⟨im.info,Nat.le_trans h.input.low im.high,im.data,by
    rw [row,BankTable.size];exact UInt64.toNat_lt _⟩

include many

theorem linked :
    CreateFresh.Linked s (payer p xs) (dest p xs) (system p xs)
      (row s p xs 1) (row s p xs 5) (row s p xs 6) (descriptor xs 5).lamports := by
  have a := BankTable.slot (table h) (i := 1) (by omega)
  have b := BankTable.slot (table h) (i := 5) (by omega)
  have y := BankTable.slot (table h) (i := 6) (by omega)
  exact ⟨a.info,b.info,y.info,a.signer,a.writable,b.writable,y.executable,b.executable,
    b.balance,by rw [row,BankTable.size];exact UInt64.toNat_lt _⟩

end Program.FirmEnrollBank
