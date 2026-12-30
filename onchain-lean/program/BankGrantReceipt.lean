import BankGrantShort

namespace Program.BankGrantReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankPair BankCalls BankWirePair BankWireSupport BankOwnerNames BankMandate
variable {xs : List SerializedAccSpec} {r : Runtime} {keys : Nat → Key}
    {a d : SerializedAccSpec} (env : BankOwner.Environment s p xs len r)
    (serial : BankAlias.Canonical xs keys)
    (size : 8 ≤ len) (tag : (message s p xs len).take 8 = OwnerGrant.tag)

def args (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  (message s p xs len).take 49

def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (r : Runtime) (keys : Nat → Key) :=
  49 ≤ len ∧ keys 0 ≠ keys 1 ∧ ∃ a d, xs = [a,d] ∧
    (message s p [a,d] len).take 8 = OwnerGrant.tag ∧
    (first s p a d).account.key = keys 0 ∧ (second s p a d).account.key = keys 1 ∧
    OwnerContract.Active r (first s p a d) (second s p a d) ∧
    legitimate (decodeAt (args s p [a,d] len) 8) (second s p a d) (clock s).time ∧
    BankPolicy.room (second s p a d)

structure Effect (s t : SvmState) (p : Ptr) (a d : SerializedAccSpec) (len : Ptr) (r : Runtime) : Prop where
  signer : a.isSigner ≠ 0
  writes : d.isWritable ≠ 0
  bank : BankWireResult.Receipt s t p a d len r (args s p [a,d] len)
  output : OwnerContract.Delegated r (clock s) (first s p a d) (second s p a d)
    (args s p [a,d] len) ([first t p a d, second t p a d],[])
  rent : ∀ i, i < 2 → s.readU64 (accPtr p [a,d] i + ABI.accLamportsOffset) =
    t.readU64 (accPtr p [a,d] i + ABI.accLamportsOffset)
  frame : OwnerOutput.Effects s t (OwnerEntry.parent p [a,d]) (second t p a d)
  before : (second t p a d).data.take 101 = (second s p a d).data.take 101
  rest : (second t p a d).data.drop 150 = (second s p a d).data.drop 150
  book : OwnerBook.Preserved [first s p a d,second s p a d] [first t p a d,second t p a d]
  changed : BankGrantUse.Applied (second s p a d) (second t p a d) (decodeAt (args s p [a,d] len) 8)

include tag in
theorem form (full : 49 ≤ len) :
    (args s p xs len).take 8 = OwnerGrant.tag ∧ (args s p xs len).length = 49 := by
  unfold args
  constructor
  · rw [List.take_take,show min 8 49 = 8 by decide,tag]
  rw [List.length_take,message,length]
  exact Nat.min_eq_left (UInt64.le_iff_toNat_le.mp full)

theorem effect (h : Context s p a d len r) (full : 49 ≤ len)
    (ix : (message s p [a,d] len).take 8 = OwnerGrant.tag)
    (ok : OwnerWire.entry p s = .ok () t) : Effect s t p a d len r := by
  have receipt := BankWireResult.committed h (grantPath h full ix) ok
  have orig := And.intro receipt.invocation.owner receipt.invocation.margin
  obtain ⟨out,host,frame⟩ := receipt.output
  obtain ⟨sel,lenEq⟩ := form ix full
  have contract := (OwnerContract.delegate_iff _ _ _ _ _ _ sel lenEq).mp host
  have ms := (inputs receipt.invocation).1.size
  have active := contract.1
  obtain ⟨_,terms,k,inc,eq⟩ := contract
  have step : Venue.Owner.delegate (second s p a d) (args s p [a,d] len) (clock s).time = some out :=
    Venue.Owner.delegate_iff.mpr ⟨terms,k,inc,(List.cons.inj (List.cons.inj (Prod.mk.inj eq).1).2).1⟩
  obtain ⟨sz,head,_,tail,rev⟩ := Venue.Owner.delegateReadback step ms lenEq
  obtain ⟨_,_,_,image⟩ := Venue.Owner.delegate_iff.mp step
  have back := BankReadback.secondData sz ⟨_,image⟩ frame
  clear image
  subst out
  have old := balances h.wire orig
  have new := balances receipt.frame.serialized orig
  refine ⟨BankPair.flags.mp active.1,BankPair.writable.mp active.2.1,receipt,?_,?_,frame,
    head,tail,⟨receipt.frame.owner,OwnerBook.delegatePreserved ms lenEq step⟩,
    ⟨?_,?_,?_,rev,fields (BankReadback.request _ _ _ _ step ms lenEq)⟩⟩
  · rw [receipt.frame.owner]
    exact (OwnerContract.delegate_iff _ _ _ _ _ _ sel lenEq).mp host
  · intro i bound
    rcases (show i = 0 ∨ i = 1 by omega) with rfl|rfl
    · exact old.1.trans new.1.symm
    exact old.2.trans new.2.symm
  · exact (congrArg UInt8.ofNat (BankUse.prefixRead head (i := 82) (n := 1) (by decide))).trans
      (BankUse.owner active).2.1
  · exact congrArg (BitVec.ofNat 256) (BankUse.prefixRead head (i := 42) (n := 32) (by decide))
  · exact congrArg UInt8.ofNat (BankUse.prefixRead head (i := 79) (n := 1) (by decide))

end Program.BankGrantReceipt
