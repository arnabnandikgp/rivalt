import BankAdminCodes
import BankShape

namespace Program.BankObserved
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open GovernInput BankTable
variable {u v : SvmState} {q pid width tag code : Ptr} {used : Nat} {e : Governance.Env}

/-! No valid header, width, original slot or address service is
assumed here. Extract the fields actually checked by a successful call. -/
structure Checked (s : SvmState) (q pid width : Ptr) : Prop where
  marker : s.mem q = ABI.nonDupMarker
  owner : readPubkey s (AccountView.ownerPtr q) = readPubkey s pid
  size : s.readU64 (q+ABI.accDataLenOffset) = width

theorem header (ok : Govern.record q pid width tag code s = .ok () t) :
    Checked s q pid width ∧ t = s := by
  simp [Govern.record,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    requireKeyEq_ok_iff,AccountView.dataLen,loadU64,rawLoadU64,loadU8,rawLoadU8,
    Owner.check,require_ok_iff,and_assoc] at ok
  exact ⟨⟨ok.1,ok.2.1,ok.2.2.1⟩,ok.2.2.2.2.2⟩

theorem owned {d : Ptr} (ok : GovernMarket.head d q pid width tag code s = .ok () t) :
    Checked s q pid width ∧ t = s := by
  simp only [GovernMarket.head,bind_ok_iff,OwnerContext.one,requireWritable_ok_iff,
    requireKeyEq_ok_iff] at ok
  obtain ⟨v,record,_,⟨_,rfl⟩,_,rfl⟩ := ok
  exact header record

theorem initial (s : SvmState) : Frame s s 0 :=
  ⟨rfl,fun _ _ => rfl,rfl⟩

def receiver (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  readPubkey s (OwnerPair.program p xs len)

structure Field (xs : List SerializedAccSpec) (k n : Nat) (program : Pubkey) : Prop where
  original : (descriptor xs k).isDup = false
  width : (descriptor xs k).dataLen.toNat = n
  owner : (descriptor xs k).owner = program

structure Input (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) : Prop where
  wire : ValidSerializedInput s p xs len
  low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  room : 248 ≤ s.stackSp.toNat

end Program.BankObserved
