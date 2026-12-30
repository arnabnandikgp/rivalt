import FirmReplaceBank

namespace Program.FirmReplaceAccess
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u v post : SvmState} {p o a b c pid ix len count : Ptr}
  {owner reg cap book out : Raw} {e : FirmRule.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key}
open BankWire
open MakerWire (row)
open BankTable (descriptor)
open FirmReplaceRoute
open FirmWriteRule (records registered publish)
open FirmReplaceBank
variable (h : Context s p xs len e keys)

theorem last (len count : Ptr) (s t : SvmState) :
    (SolanaM.require (len >= 16) Err.invalidInstructionData >>= fun _ =>
      SolanaM.require (count == 4) 6000) s = .ok () t ↔
      (16 ≤ len.toNat ∧ count.toNat = 4) ∧ t = s := by
  simp [bind_ok_iff,require_ok_iff,UInt64.le_iff_toNat_le,← UInt64.toNat_inj,and_assoc]

include h

theorem spec (four : xs.length = 4) (orig : BankOriginal.Unique xs) :
    Spec s (gate p len xs s) 304 (Prepared s p xs len e) := by
  have tab := table h orig
  have payer := BankTable.slot (i := 0) tab (by omega)
  have acct := BankTable.slot (i := 3) tab (by omega)
  have ha := image h (i := 1) (by omega) (orig 1 (by omega))
  have hb := image h (i := 2) (by omega) (orig 2 (by omega))
  have hc := image h (i := 3) (by omega) (orig 3 (by omega))
  have id := programId h
  have room := h.room
  have sign (t : SvmState) :
      requireSigner (accPtr p xs 0) Err.missingRequiredSignature s = .ok () t ↔
        (row s p xs 0).signer = true ∧ t = s := by
    rw [requireSigner_ok_iff,payer.signer]
  have rest (t : SvmState) (ok : roles p len xs s = .ok () t) (fr : Frame s t 216) :=
    let check := FirmGate.check (e := e) (MakerHeader.later hc fr) (keyAfter id fr) (by
      rw [SvmState.readU8,fr.keep _ acct.flag];exact acct.writable)
      (by have := fr.level;omega) (h.lookup four orig t ok)
    combine check (fun u hit r =>
      let sz : (row s p xs 3).data.length = 1750 := (check.iff.mp ⟨u,hit⟩).1.2.2.1
      GovernCheck.before (FirmReplaceGuard.link (owner := row s p xs 0) (cap := row s p xs 2)
        (keyAfter payer.info.address (compose fr r)) (keyAfter hb.info.address (compose fr r))
        (MakerHeader.later hc (compose fr r)) sz)
        (asSpec (last len (UInt64.ofNat xs.length) u)))
  have front := FirmPermitHeader.both (e := e) ha hb id
  apply GovernCheck.change (GovernCheck.before sign (MakerBound.guarded front (fun valid =>
    combine (FirmPermit.spec (owner := row s p xs 0) payer.info.address ha hb valid (by omega)
      (h.service four (orig 1 (by omega)) (orig 2 (by omega)) valid)) rest)))
  rw [MakerRoute.countEq h.input.wire,four]
  simp only [Prepared,FirmGate.checked,and_true,and_assoc]
  grind

theorem entered (ok : gate p len xs s = .ok () t) :
    xs.length = 4 ∧ BankOriginal.Unique xs ∧ Prepared s p xs len e ∧ Frame s t 304 := by
  obtain ⟨four,orig⟩ := original h ok
  have pass := spec h four orig
  exact ⟨four,orig,pass.iff.mp ⟨t,ok⟩,pass.frame t ok⟩

end Program.FirmReplaceAccess
