import BankProtocolStart
import BankRegWrite

namespace Program.BankCreateImage
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankRegWrite BankSetupMap GovernInput BankWire
variable {w post : SvmState} {n : Ptr} {bs : Bytes} {used : Nat}

def Image (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (i : Nat)
    (n : Ptr) (program : Key) (bs : Bytes) :=
  (∀ k : Ptr, s.stackSp.toNat ≤ k.toNat →
    Outside (accPtr p xs 0) (accPtr p xs i) n k → post.mem k = s.mem k) ∧
  post.logs = s.logs ∧
  post.readU64 (accPtr p xs i + ABI.accDataLenOffset) = n ∧
  image s post p xs i n =
    {(row s p xs i) with account := {(row s p xs i).account with program := program},data := bs}

theorem single {payer program : Key} {cash fee : Nat}
    (tab : Table s p xs len) (idx : i < xs.length)
    (auth : Frame s t used) (call : Call t w (accPtr p xs 0) (accPtr p xs i) n)
    (save : Store w post (accPtr p xs 1) (accPtr p xs i) 0 bs [])
    (sz : bs.length = n.toNat)
    (alloc : Allocated w (accPtr p xs 0) (accPtr p xs i) (OwnerPair.program p xs len) n
      payer program cash fee) :
    Image s post p xs i n program bs := by
  have lev := auth.level
  have low := call.stack
  have lo := (bound tab idx).base
  have sp := tab.below
  have off := (bound tab idx).data
  have room : (accPtr p xs i).toNat+88 ≤ 2^64 := by
    have := (AccountView.dataPtr (accPtr p xs i)).toNat_lt
    omega
  have same : BankFrame.same w post (accPtr p xs i) 88 := by
    intro k first last
    exact save.keep k (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  obtain ⟨keep,logs⟩ := BankRegWrite.frame tab idx auth call save sz
  rw [OwnerTriple.noneLogged] at logs
  refine ⟨fun k high no => keep k high no (by unfold inSpanNat;omega),logs,
    (BankFrame.word same room 80 (by decide)).trans alloc.length,?_⟩
  have owner : readPubkey post (AccountView.ownerPtr (accPtr p xs i)) =
      readPubkey w (AccountView.ownerPtr (accPtr p xs i)) :=
    BankFrame.pubkey same room 40 (by decide)
  have ownerEq : identity (readPubkey w (AccountView.ownerPtr (accPtr p xs i))) = program :=
    (AccountImage.keyEq (BankWire.stored alloc.owner.above alloc.owner.bytes.fits).bytes.data
      alloc.owner.bytes.data).mp rfl
  have data : bytes post (AccountView.dataPtr (accPtr p xs i)) n.toNat = bs := by
    rw [← sz]
    exact BankWire.readback _ _ _ save.data
  simp only [BankRegWrite.image,owner,ownerEq,data]

end Program.BankCreateImage
