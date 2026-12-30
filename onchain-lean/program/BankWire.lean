import OwnerPairSpec

namespace Program.BankWire
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
variable {s t : SvmState} {p q len : Ptr} {a d : SerializedAccSpec} {xs : List SerializedAccSpec}
    {i j : Nat} {r : Runtime} {now : RiskWire.Clock} {m o : Raw}

/-! Project original, nonduplicate slots directly from a valid
serialized invocation. Header flags, keys and lengths come from the
runtime descriptors. Data bytes come only from their declared windows. -/
def bytes (s : SvmState) (p : Ptr) (n : Nat) : Bytes :=
  List.ofFn fun k : Fin n => s.mem (p+UInt64.ofNat k.val)

def identity (k : Pubkey) : Key := BitVec.ofNat 256 (decode (AccountImage.pub k))

def raw (s : SvmState) (p : Ptr) (a : SerializedAccSpec) : Raw :=
  ⟨⟨identity a.key,identity a.owner,a.isWritable != 0⟩,a.isSigner != 0,a.isExecutable != 0,
    bytes s (AccountView.dataPtr p) a.dataLen.toNat⟩

def message (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  bytes s (OwnerPair.message p xs) len.toNat

def program (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  identity (readPubkey s (OwnerPair.program p xs len))

theorem length (s : SvmState) (p : Ptr) (n : Nat) : (bytes s p n).length = n := List.length_ofFn

theorem image (fit : p.toNat+i ≤ 2^64) : BytesAt s p (bytes s p i) := by
  refine ⟨by rw [length];exact fit,?_⟩
  intro k h
  simp only [bytes,List.getElem_ofFn]

theorem stored (below : s.stackSp.toNat ≤ p.toNat) (fit : p.toNat+32 ≤ 2^64) :
    Address.Stored s p (identity (readPubkey s p)) :=
  ⟨below,⟨by rw [width];exact fit,Address.resultKey s p⟩⟩

theorem readback (s : SvmState) (p : Ptr) (xs : Bytes) (im : BytesAt s p xs) :
    bytes s p xs.length = xs := by
  apply AccountImage.unique (length ..) (image im.fits).data im.data

theorem same {k l : Pubkey} : identity k = identity l ↔ k = l := by
  have back (a : Pubkey) : encode 32 (identity a).toNat = AccountImage.pub a := by
    obtain ⟨bound,eq⟩ := Output.recover (AccountImage.pub a)
    have len : (AccountImage.pub a).length = 32 := by simp [AccountImage.pub,width]
    rw [len] at bound eq
    rw [identity,BitVec.toNat_ofNat,Nat.mod_eq_of_lt (by exact bound),eq]
  constructor
  · intro eq
    exact AccountImage.samePub.mp (by rw [← back,← back,eq])
  · exact congrArg _

end Program.BankWire
