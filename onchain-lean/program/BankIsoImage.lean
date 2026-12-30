import BankIsoRead

namespace Program.BankIsoImage
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open CreateIso (payer marginPtr marketPtr dst system)
open BankCreationAccess
variable {w post : SvmState} {b : UInt8} {op : Op} {n : Ptr} {used : Nat}
open BankIsoStart BankSetupLedger
open BankIsoShape BankIsoRead

open BankRegWrite BankWire
variable {par out : Raw} {extent : Nat} {bs : Bytes} {events : List Bytes}

/-- An allocation can be preceded by a full margin update. Its header
is separate from any parent data inside the ABI growth allowance. -/
theorem header (tab : Table s p xs len) (idx : i < xs.length)
    (auth : Frame s t used) (call : Call t w (accPtr p xs 0) (accPtr p xs i) n)
    (save : Store w post (accPtr p xs 1) (accPtr p xs i) extent bs events)
    {payer : Key} {cash fee : Nat} (sz : bs.length = n.toNat)
    (left : 1 < i) (small : extent ≤ 10240)
    (alloc : Allocated w (accPtr p xs 0) (accPtr p xs i) (OwnerPair.program p xs len) n
      payer e.runtime.clearing cash fee) :
    post.readU64 (accPtr p xs i + ABI.accDataLenOffset) = n ∧
    image s post p xs i n =
      {(row s p xs i) with account := {(row s p xs i).account with program := e.runtime.clearing},data := bs} := by
  have lev := auth.level
  have low := call.stack
  have lo := (bound tab idx).base
  have sp := tab.below
  have off := (bound tab idx).data
  have sep := boundary tab left idx (n := 10240) (by decide)
  unfold GovernRoute.data at sep
  have room : (accPtr p xs i).toNat+88 ≤ 2^64 := by
    have := (AccountView.dataPtr (accPtr p xs i)).toNat_lt
    omega
  have same : BankFrame.same w post (accPtr p xs i) 88 := by
    intro k first last
    exact save.keep k (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  refine ⟨(BankFrame.word same room 80 (by decide)).trans alloc.length,?_⟩
  have owner : readPubkey post (AccountView.ownerPtr (accPtr p xs i)) =
      readPubkey w (AccountView.ownerPtr (accPtr p xs i)) :=
    BankFrame.pubkey same room 40 (by decide)
  have program : identity (readPubkey w (AccountView.ownerPtr (accPtr p xs i))) = e.runtime.clearing :=
    (AccountImage.keyEq (BankWire.stored alloc.owner.above alloc.owner.bytes.fits).bytes.data
      alloc.owner.bytes.data).mp rfl
  have data : bytes post (AccountView.dataPtr (accPtr p xs i)) n.toNat = bs := by
    rw [← sz]
    exact BankWire.readback _ _ _ save.data
  simp only [BankRegWrite.image,owner,program,data]

theorem size {a : Raw} (len : a.data.length = 1698) (rev : UInt64) :
    (CreateIsoParent.parent a rev).data.length = 1698 := by
  have old := length64 a.data 101 rev (by omega)
  exact (overwrite (write64 a.data 101 rev) (encode 2 (Wire.read a.data 99 2 + 1)) 99
    (by rw [Wire.width];omega)).1.trans (old.trans len)

abbrev updated (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  {(row s p xs 1) with data := BankWire.bytes post (AccountView.dataPtr (marginPtr p xs)) 1698}

theorem store (save : CreateIsoWrite.Saved w post (payer p xs) (marginPtr p xs)
    (dst p xs) par out) (length : par.data.length = 1698) :
    Store w post (marginPtr p xs) (dst p xs) 1698 out.data [] ∧
    BankWire.bytes post (AccountView.dataPtr (marginPtr p xs)) 1698 = par.data := by
  obtain ⟨_,_,t,f,both⟩ := save
  refine ⟨⟨both.right,fun k high no away => (both.frame k (by rw [length];exact no) away).trans
    (f.keep k high),?_⟩,?_⟩
  · rw [OwnerTriple.noneLogged]
    exact congrArg (fun v => v.2.2.1) (both.quiet.trans f.trace)
  · rw [← length]
    exact BankWire.readback _ _ _ both.left

end Program.BankIsoImage
