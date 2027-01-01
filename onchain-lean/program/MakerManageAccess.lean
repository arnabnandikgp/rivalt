import MakerManageBank

namespace Program.MakerManageAccess
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open MakerInitRule (part)
open Governance (asBytes)
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {owner ctrl book out : Raw} {msg event : Bytes}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : MakerRule.Env}
open MakerManageRule
open MakerManageRoute
open BankWire
open MakerWire (row)
open BankTable (descriptor)
open MakerManageBank
variable (h : Context s p xs len e keys)

theorem finish (k : Key) (addr : Address.Stored s (name o) k)
    (im : MakerHeader.Image s b book) (size : 619 ≤ book.data.length)
    (len count : Ptr) (three : count.toNat = 3) :
    Spec s ((do
      requireKeyEq (data b+10) (name o) 2001
      SolanaM.require (len >= 485) Err.invalidInstructionData
      SolanaM.require (count == 3) 6000 : SolanaM Unit) s) 0
      (key book 10 = k ∧ 485 ≤ len.toNat) := by
  have own : AccountImage.KeyAt s (data b+10) (key book 10) := AccountImage.asKey im.bytes 10 (by omega)
  apply asSpec
  intro t
  have num : count = 3 := UInt64.toNat_inj.mp three
  simp [bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,require_ok_iff,AccountImage.keyEq own addr.bytes.data,
    num,UInt64.le_iff_toNat_le,and_assoc]
  exact fun _ => and_comm

include h

theorem spec (three : xs.length = 3) (orig : BankOriginal.Unique xs) :
    Spec s (gate p len xs s) 232 (Prepared s p xs len e) := by
  have tab := table h orig
  have payer := BankTable.slot (i := 0) tab (by omega)
  have ctrl := BankTable.slot (i := 1) tab (by omega)
  have book := BankTable.slot (i := 2) tab (by omega)
  have im := image h (i := 2) (by omega) orig
  have room := h.room
  have check := MakerBound.bookBound (e := e) im (programId h) (by omega) (h.bookKey three orig)
  have sign (t : SvmState) :
      requireSigner (accPtr p xs 0) Err.missingRequiredSignature s = .ok () t ↔
        (row s p xs 0).signer = true ∧ t = s := by
    rw [requireSigner_ok_iff,payer.signer]
  have marker (t : SvmState) : requireNonDup (accPtr p xs 1) Err.invalidAccountData s = .ok () t ↔
      True ∧ t = s := by
    rw [requireNonDup_ok_iff,ctrl.info.marker];simp
  have co (t : SvmState) :
      requireSigner (accPtr p xs 1) Err.missingRequiredSignature s = .ok () t ↔
        (row s p xs 1).signer = true ∧ t = s := by
    rw [requireSigner_ok_iff,ctrl.signer]
  have wr (t : SvmState) :
      requireWritable (accPtr p xs 2) 2000 s = .ok () t ↔
        (row s p xs 2).account.writable = true ∧ t = s := by
    rw [requireWritable_ok_iff,book.writable]
  have rest (t : SvmState) (ok : MakerPublish.book (accPtr p xs 2)
      (OwnerPair.program p xs len) s = .ok () t) (fr : Frame s t 104) :
      Spec t ((do
        MakerManage.controller (accPtr p xs 1) (data (accPtr p xs 2)+106)
        requireKeyEq (data (accPtr p xs 2)+10) (name (accPtr p xs 0)) 2001
        SolanaM.require (len >= 485) Err.invalidInstructionData
        SolanaM.require (UInt64.ofNat xs.length == 3) 6000 : SolanaM Unit) t) 128
        (e.address (seeds (row s p xs 2)) = some (row s p xs 1).account.key ∧
          key (row s p xs 2) 10 = (row s p xs 0).account.key ∧ 485 ≤ len.toNat) := by
    have live := check.iff.mp ⟨t,ok⟩
    simp only [MakerRule.bound,Bool.and_eq_true,decide_eq_true_eq] at live
    have service := MakerManageController.spec (by have := fr.level;omega)
      (keyAfter ctrl.info.address fr) (data (accPtr p xs 2)+106)
    rw [h.controller three orig t ok] at service
    exact combine service (fun _ _ second =>
      finish _ (keyAfter payer.info.address (compose fr second))
        (MakerHeader.later im (compose fr second)) live.1.1.1.2 len _
        ((MakerRoute.countEq h.input.wire).trans three))
  apply GovernCheck.change (GovernCheck.before sign (GovernCheck.before marker
    (GovernCheck.before co (GovernCheck.before wr (combine check rest)))))
  simp only [Prepared,authority,Bool.and_eq_true,beq_iff_eq,true_and,and_assoc]

theorem entered (ok : gate p len xs s = .ok () t) :
    xs.length = 3 ∧ BankOriginal.Unique xs ∧ Prepared s p xs len e ∧ Frame s t 232 := by
  obtain ⟨three,orig⟩ := original h ok
  have pass := spec h three orig
  exact ⟨three,orig,pass.iff.mp ⟨t,ok⟩,pass.frame t ok⟩

end Program.MakerManageAccess
