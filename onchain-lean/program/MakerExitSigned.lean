import MakerExitAccess
import MakerSigned

namespace Program.MakerExitSigned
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
open MakerExitBank MakerExitAccess
variable (h : Context s p xs len e keys)
variable {post : SvmState} {rr mm : Raw} {code : Ptr}

def Ready (reg m : Raw) :=
  MakerExitRule.Free m ∧ (word m 101).toNat+1 < 2^64 ∧ (word reg 206).toNat+1 < 2^64

def Accept (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : MakerExitRequest.Env) (keys : Nat → Key) :=
  xs.length = 3 ∧ BankAlias.Distinct keys xs.length ∧ Select s p len xs ∧
    Prepared s p xs e ∧ Ready (row s p xs 1) (row s p xs 2)

theorem ready :
    Ready reg m ↔ MakerExitRule.retire reg m ≠ none := by
  rw [Ne,MakerExitRule.refusal]
  simp [Ready,not_or]
  omega

theorem output (ok : MakerExitRequest.execute e (message s p xs len)
    [row s p xs 0,row s p xs 1,row s p xs 2] = some [row s p xs 0,rr,mm]) :
    Ready (row s p xs 1) (row s p xs 2) := by
  rw [ready,(MakerExitRequest.admission.mp ok).2.2]
  exact nofun

include h

theorem decision :
    Accept s p xs len e keys ↔ xs.length = 3 ∧ BankOriginal.Unique xs ∧ Select s p len xs ∧
      Prepared s p xs e ∧ Ready (row s p xs 1) (row s p xs 2) := by
  rw [Accept,BankAlias.distinct h.serial]

theorem entered (ok : gate p len xs s = .ok () t) :
    xs.length = 3 ∧ BankOriginal.Unique xs ∧ Prepared s p xs e ∧ Frame s t 192 := by
  obtain ⟨three,orig⟩ := original h ok
  have pass := spec h three orig
  exact ⟨three,orig,pass.iff.mp ⟨t,ok⟩,pass.frame t ok⟩

theorem inner (tag : Select s p len xs) (ok : gate p len xs s = .ok () t) :
    MakerExitRequest.Output t (data (accPtr p xs 1)) (data (accPtr p xs 2)) e
      (message s p xs len) (row s p xs 0) (row s p xs 1) (row s p xs 2) (update p xs t) := by
  obtain ⟨three,orig,auth,fr⟩ := entered h ok
  have r := MakerHeader.later (image h (i := 1) (by omega) orig) fr
  have ma := MakerHeader.later (image h (i := 2) (by omega) orig) fr
  exact MakerExitRequest.afterValidation tag.2 auth r.bytes ma.bytes (order h three orig auth)

end Program.MakerExitSigned
