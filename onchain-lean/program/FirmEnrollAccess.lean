import FirmEnrollProtocol

namespace Program.FirmEnrollAccess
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
open FirmEnrollBank
variable (h : Context s p xs len env addr keys) (many : 7 ≤ xs.length)
  (tag : Select s p len xs)
open FirmEnrollFront
open FirmEnrollRequest
open BankSetupMap (Call Outside)
variable {i : Nat}
open FirmEnrollScope FirmEnrollStart
variable (opened : allocating s t p xs len bump)
    (initial : Blank s t u p xs len (rt s env addr).env bump)
    (pre : Front s p xs (rt s env addr).env)

def Roles (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : FirmRule.Env) :=
  FirmWriteRule.permission e (row s p xs 0) (row s p xs 2) = true ∧
  FirmWriteRule.registered e (row s p xs 1) (row s p xs 3) (row s p xs 4) = true

theorem quiet (p len : Ptr) (xs : List SerializedAccSpec) :
    BankTrace.Silent (verify p len xs) := by
  unfold verify FirmEnrollRoute.after
  apply BankTrace.bind (FirmEnrollProtocol.quiet _ _ _)
  intro
  apply BankTrace.bind (FirmPermit.silent _ _ _ _)
  exact fun _ => BankTrace.require _ _

include h many tag opened initial pre

theorem spec : Spec u (verify p len xs u) 288
    (xs.length = 7 ∧ Roles s p xs (rt s env addr).env) := by
  have tab := table h
  have room := initial.slack
  have gov := (retained tab many (i := 0) (by omega) (by decide) (by decide) initial.scope).1
  have cfg := (retained tab many (i := 2) (by omega) (by decide) (by decide) initial.scope).1
  have reg := (retained tab many (i := 3) (by omega) (by decide) (by decide) initial.scope).1
  have cap := (retained tab many (i := 4) (by omega) (by decide) (by decide) initial.scope).1
  have owner := (allocated h many tag opened).signer
  have signer : Address.Stored u (name (payer p xs)) (row s p xs 1).account.key :=
    ⟨by rw [initial.chunk.level];exact owner.above,
      initial.chunk.keep owner.bytes (.inr (by rw [width];exact BankSetupSpace.key tab (by decide) (by omega)))⟩
  have first := FirmEnrollProtocol.spec (gov := row s p xs 0) (e := (rt s env addr).env)
    gov.info.address cfg pre.2.2.2.1 (by omega) (h.protocol many tag t bump u opened initial.saved)
  have count (w z : SvmState) : SolanaM.require (UInt64.ofNat xs.length == 7) 6000 w = .ok () z ↔
      xs.length = 7 ∧ z = w := by
    rw [require_ok_iff,beq_iff_eq,← UInt64.toNat_inj,MakerRoute.countEq h.input.wire];rfl
  have second (v : SvmState)
      (ok : FirmEnroll.protocol (accPtr p xs 0) (accPtr p xs 2) (program p xs len) u = .ok () v)
      (fr : Frame u v 72) :=
    let permit := FirmPermit.spec (owner := row s p xs 1) (keyAfter signer fr)
      (MakerHeader.later reg fr) (MakerHeader.later cap fr) pre.2.2.2.2 (by have := fr.level;omega)
      (h.role many tag t bump u v opened initial.saved ok)
    combine permit (fun w _ _ => asSpec (count w))
  apply GovernCheck.change (combine first second)
  unfold Roles
  exact and_assoc.symm.trans and_comm

end Program.FirmEnrollAccess
