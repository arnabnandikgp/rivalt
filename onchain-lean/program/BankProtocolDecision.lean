import BankCreateImage

namespace Program.BankProtocolDecision
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankProtocolStart BankWire CreateProtocol
variable {post : SvmState}

def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) :=
  Shape xs len ∧ BankAlias.Distinct keys xs.length ∧
    CreateReceipt.Allowed s (accPtr p xs 0) e (row s p xs 0) (row s p xs 1) (row s p xs 2)

theorem canonical (tag : Selector s p xs len .protocol) :
    Creation.arguments (message s p xs len) = ix := (argument tag).2.trans tag

theorem rows (s : SvmState) (p : Ptr) (sh : Shape xs len) :
    records s p xs = [row s p xs 0,row s p xs 1,row s p xs 2] := by
  rw [records,sh.1.1]
  rfl

variable (h : Context s p xs len e keys)
include h

theorem decision :
    GovernProof.Success (CreateWire.entry p s) ↔ Request s p xs len e keys := by
  constructor
  · rintro ⟨post,ok⟩
    have sh := BankProtocolStart.required h ok
    rw [route h.wire h.tag sh.1] at ok
    exact ⟨sh,(BankAlias.distinct h.canonical).mp (unique sh),
      (CreateReceipt.accepted (link h sh)).mp ⟨post,ok⟩⟩
  · rintro ⟨sh,_,rule⟩
    rw [route h.wire h.tag sh.1]
    exact (CreateReceipt.accepted (link h sh)).mpr rule

theorem output (ok : CreateWire.entry p s = .ok () post) :
    let a := row s p xs
    let out := BankRegWrite.image s post p xs 1 42
    Creation.dispatch e (Creation.arguments (message s p xs len)) (records s p xs) =
      some [a 0,out,a 2] ∧ BankCreateImage.Image s post p xs 1 42 e.runtime.clearing out.data ∧
    CreateReceipt.Writes s post (accPtr p xs 0) (accPtr p xs 1) (OwnerPair.program p xs len)
      e (a 0) out := by
  have sh := BankProtocolStart.required h ok
  have m := link h sh
  rw [route h.wire h.tag sh.1] at ok
  obtain ⟨ready,b,t,find,step⟩ := (run m.input post).mp ok
  obtain ⟨lookup,u,call,rfl⟩ := (CreateReceipt.found m b t).mp find
  simp only [CreateProtocol.tail,bind_ok_iff,OwnerContext.one] at step
  obtain ⟨w,invoke,v,auth,save⟩ := step
  have frame := h.frame sh b w ⟨(CreateFresh.fresh m.input).mpr ⟨ready,rfl⟩,_,find,invoke⟩
  have alloc := (created (m.system ready b lookup u call) invoke).2
  unfold cost at alloc
  rw [m.schedule u call] at alloc
  obtain ⟨localGov,rfl⟩ := (CreateFresh.governance alloc.signer.bytes.data).mp auth
  obtain ⟨out,written,changes⟩ := CreateStore.saved alloc.zero (by simp [Creation.zeros])
    alloc.signer m.separate b
  rw [written] at save
  cases save
  have cnt : xs.length = 3 := sh.1.1
  have full := BankCreateImage.single (table h sh) (by omega : 1 < xs.length)
    (BankObserved.initial s) frame (BankRegWrite.single changes)
    (by simp [CreateStore.protocolBytes,asBytes,Wire.width]) alloc
  dsimp only
  rw [canonical h.tag,rows s p sh,full.2.2.2]
  exact ⟨(host ..).mpr ⟨ready,localGov,b,lookup,rfl⟩,full,_,alloc,changes⟩

end Program.BankProtocolDecision
