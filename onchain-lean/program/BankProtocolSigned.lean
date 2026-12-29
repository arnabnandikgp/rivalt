import BankProtocolSettle

namespace Program.BankProtocolSigned
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankProtocolStart BankProtocolDecision BankProtocolTrial BankWire
open BankSetupLedger

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) : SvmStep Unit → Prop
  | .ok _ post =>
    let out := BankRegWrite.image s post p xs 1 42
    let a := row s p xs
    Request s p xs len e keys ∧
    Creation.dispatch e (Creation.arguments (message s p xs len)) (records s p xs) =
      some [a 0,out,a 2] ∧ BankCreateImage.Image s post p xs 1 42 e.runtime.clearing out.data ∧
    funds post (accPtr p xs 1) = cost s 42 ∧
    funds post (accPtr p xs 0) + funds post (accPtr p xs 1) = cash xs 0
  | .err code post =>
    ¬ Request s p xs len e keys ∧ Failure s p xs len code post ∧
    OwnerReceipt.visible s (.err code post) = s

variable (h : Context s p xs len e keys)
include h

theorem refused :
    (¬ Request s p xs len e keys) ↔
    ∃ code v, CreateWire.entry p s = .err code v ∧
      Failure s p xs len code v ∧ OwnerReceipt.visible s (CreateWire.entry p s) = s := by
  rw [← decision h]
  constructor
  · intro no
    obtain ⟨code,v,err,unchanged⟩ := BankShape.rollback no
    exact ⟨code,v,err,failed h.wire h.tag err,unchanged⟩
  · rintro ⟨_,_,bad,_⟩ ⟨_,ok⟩
    rw [bad] at ok
    contradiction

theorem complete : Receipt s p xs len e keys (CreateWire.entry p s) := by
  cases result : CreateWire.entry p s with
  | ok r post =>
    cases r
    have req := (decision h).mp ⟨post,result⟩
    have tab := table h req.1
    have cnt : xs.length = 3 := req.1.1.1
    have idx : 1 < xs.length := by omega
    obtain ⟨call,image,writes⟩ := output h result
    obtain ⟨_,credit,total⟩ := CreateSettle.balances writes (before tab (Nat.zero_le 1) idx)
      (before tab (Nat.le_refl 1) idx) req.2.2.1
    exact ⟨req,call,image,credit,total.trans
      (congrArg UInt64.toNat (slot tab (by omega : 0 < xs.length)).balance)⟩
  | err code v =>
    have bad := failed h.wire h.tag result
    exact ⟨(refused h).mpr ⟨code,v,result,bad,by rw [result];rfl⟩,bad,rfl⟩

theorem foreignSigner {b : UInt8} (sh : Shape xs len)
    (ready : CreateFresh.Ready (row s p xs 0) (row s p xs 1) (row s p xs 2) 0)
    (lookup : e.derive [Creation.seed "cfg"] = some ((row s p xs 1).account.key,b))
    (paid : cost s 42 ≤ funds s (accPtr p xs 0))
    (foreign : (row s p xs 0).account.key ≠ Creation.localGov) :
    ∃ w, CreateWire.entry p s = .err 6001 w ∧
      Allocated w (accPtr p xs 0) (accPtr p xs 1) (OwnerPair.program p xs len) 42
        (row s p xs 0).account.key e.runtime.clearing (funds s (accPtr p xs 0)) (cost s 42) ∧
      OwnerReceipt.visible s (CreateWire.entry p s) = s := by
  rw [route h.wire h.tag sh.1]
  exact CreateSettle.late (link h sh) ready lookup paid foreign

end Program.BankProtocolSigned
