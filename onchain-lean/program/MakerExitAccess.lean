import MakerExitBank

namespace Program.MakerExitAccess
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u : SvmState} {p o a b pid len count : Ptr}
  {owner reg m : Raw} {e : MakerExitRequest.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key}
open MakerExitRoute MakerExitBound MakerExitLookup
open MakerExitRequest (registrationSeeds marginSeeds authorized)
open BankWire
open BankTable (descriptor)
open MakerWire (row)
open MakerExitBank
variable (h : Context s p xs len e keys)
include h

theorem spec (three : xs.length = 3) (orig : BankOriginal.Unique xs) :
    Spec s (gate p len xs s) 192 (Prepared s p xs e) := by
  have tab := table h orig
  have payer := BankTable.slot (i := 0) tab (by omega)
  have r := BankTable.slot (i := 1) tab (by omega)
  have ma := BankTable.slot (i := 2) tab (by omega)
  have hi := image h (i := 1) (by omega) orig
  have hj := image h (i := 2) (by omega) orig
  have room := h.room
  have regTest := regSpec (owner := row s p xs 0) (m := row s p xs 2)
    (e := e) payer.info.address hi ma.info.address (programId h) r.writable
    (by omega) (h.registration three orig)
  have sign (t : SvmState) :
      requireSigner (accPtr p xs 0) Err.missingRequiredSignature s = .ok () t ↔
        (row s p xs 0).signer = true ∧ t = s := by
    rw [requireSigner_ok_iff,payer.signer]
  have marker (t : SvmState) : requireNonDup (accPtr p xs 2) 2040 s = .ok () t ↔
      True ∧ t = s := by
    rw [requireNonDup_ok_iff,ma.info.marker]
    simp
  have finish (t u : SvmState) :
      SolanaM.require (UInt64.ofNat xs.length == 3) 6000 t = .ok () u ↔ True ∧ u = t := by
    rw [require_ok_iff,three]
    simp
  have remaining (t : SvmState) (ok : MakerExit.registration (accPtr p xs 0)
      (accPtr p xs 1) (accPtr p xs 2) (OwnerPair.program p xs len) s = .ok () t)
      (fr : Frame s t 88) :=
    let full := (regTest.iff.mp ⟨t,ok⟩).1.2.2.1
    let second := marginSpec (owner := row s p xs 0) (e := e)
      (keyAfter payer.info.address fr) (MakerHeader.later hi fr) (MakerHeader.later hj fr)
      (keyAfter (programId h) fr) (by
        rw [SvmState.readU8,fr.keep _ ma.flag]
        exact ma.writable)
      (by have := fr.level;omega) full (h.margin three orig t ok)
    combine second (fun u _ _ => asSpec (finish u))
  apply GovernCheck.change (GovernCheck.before sign
    (GovernCheck.before marker (combine regTest remaining)))
  simp only [Prepared,equivalent,and_true,true_and]

theorem success :
    GovernProof.Success (gate p len xs s) ↔
      xs.length = 3 ∧ BankOriginal.Unique xs ∧ Prepared s p xs e := by
  constructor
  · rintro ⟨t,ok⟩
    obtain ⟨three,orig⟩ := original h ok
    exact ⟨three,orig,(spec h three orig).iff.mp ⟨t,ok⟩⟩
  rintro ⟨three,orig,ok⟩
  exact (spec h three orig).iff.mpr ok

end Program.MakerExitAccess
