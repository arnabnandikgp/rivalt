import FirmEnrollAccess

namespace Program.FirmEnrollInput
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
open FirmEnrollAccess

abbrev body (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  (message s p xs len).drop 8
abbrev depth (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  word (row s p xs 4) 158
abbrev result (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : FirmRule.Env)
    (bump : UInt8) :=
  FirmReplace.replace e (proto s p xs e bump) (body s p xs len) 0 (depth s p xs)

include h many tag opened initial pre

theorem inner (ok : verify p len xs u = .ok () v) :
    FirmInstalledWriter.Outcome v (targetBook p xs) (rt s env addr).env
      (proto s p xs (rt s env addr).env bump) (body s p xs len) 0 (depth s p xs)
      (write p len xs v) ∧ Frame u (MakerClock.stamp v) 328 := by
  have fr := (spec h many tag opened initial pre).frame v ok
  have tab := table h
  have cap := (retained tab many (i := 4) (by omega) (by decide) (by decide) initial.scope).1
  have low := Nat.le_trans initial.scope.stack h.input.low
  have above : u.stackSp.toNat ≤ (targetBook p xs).toNat :=
    Nat.le_trans low (BankTable.slot tab (i := 5) (by omega)).high
  have tail : (targetBook p xs).toNat+1750 ≤ (OwnerPair.message p xs).toNat :=
    BankSetupSpace.message tab (i := 5) (n := 1750) (by omega) (by decide)
  have now := OwnerScratch.keepInput (instruction tab many initial.scope) (by omega) (below fr)
  obtain ⟨bs,offset,lenEq⟩ := FirmReplaceInput.suffix h.input.wire now tag.1
  have level := fr.level
  have align := initial.align
  have room := initial.slack
  have tr := fr.trace
  simp only [traceOf,Prod.mk.injEq] at tr
  have input : FirmAfterScan.Input v (targetBook p xs) (OwnerPair.message p xs+8)
      (proto s p xs (rt s env addr).env bump) (body s p xs len) (rt s env addr).env :=
    ⟨OwnerScratch.keepInput initial.chunk.write.data above (below fr),initial.chunk.len,bs,
      Nat.le_trans tail (offset.symm ▸ Nat.le_add_right _ _),by omega,
      ⟨by omega,by omega,by omega,tr.2.1.trans initial.slot,by rw [tr.1,initial.time]⟩,
      by rw [proto,FirmEnrollBlank.emptySize];decide⟩
  have ep : loadU64 (data (lane p xs)) 158 v = .ok (depth s p xs) v :=
    congrArg (fun k => SvmStep.ok k v) (OwnerRead.wordAt (MakerHeader.later cap fr).bytes 158
      (by rw [(FirmPermit.sizes pre.2.2.2.2).2];decide))
  rw [write,update,MakerClock.bind ep]
  exact ⟨FirmInstalledWriter.complete input lenEq,compose fr (FirmAfterScan.clock input).2.2⟩

end Program.FirmEnrollInput
