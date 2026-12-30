import BankWireSupport

namespace Program.BankRetireEffect
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankPair BankWire BankCalls
variable {xs : List SerializedAccSpec} {r : Runtime} {keys : Nat → Key}
    {addr dst : SerializedAccSpec} {sender margin result : Raw}
    (env : BankOwner.Environment s p xs len r) (serial : BankAlias.Canonical xs keys)
    (size : 8 ≤ len) (tag : (message s p xs len).take 8 = OwnerRetire.closeTag)
open BankOwnerNames
open BankRetireLedger BankRetireReuse BankWireSupport

structure Effect (s t : SvmState) (p : Ptr) (a d : SerializedAccSpec) (len : Ptr) (r : Runtime) : Prop where
  signer : a.isSigner ≠ 0
  writes : d.isWritable ≠ 0
  bank : BankWireResult.Receipt s t p a d len r OwnerRetire.closeTag
  output : OwnerContract.Retired r (first s p a d) (second s p a d)
    ([first t p a d, second t p a d],[])
  ownerRent : s.readU64 (accPtr p [a,d] 0 + ABI.accLamportsOffset) =
    t.readU64 (accPtr p [a,d] 0 + ABI.accLamportsOffset)
  marginRent : s.readU64 (accPtr p [a,d] 1 + ABI.accLamportsOffset) =
    t.readU64 (accPtr p [a,d] 1 + ABI.accLamportsOffset)
  frame : OwnerOutput.Effects s t (OwnerEntry.parent p [a,d]) (second t p a d)
  status : BankExit.Retired (second s p a d) (second t p a d)
  invalidated : ∀ who time bit,
    ¬ BankScope.current (second t p a d) (word (second s p a d) 101) who time bit
  disabled : Dead (second t p a d)
  ledger : ∀ book, Stable (second s p a d) (second t p a d) book

theorem effect (h : Context s p addr dst len r) (size : 8 ≤ len)
    (ix : (message s p [addr,dst] len).take 8 = OwnerRetire.closeTag)
    (ok : OwnerWire.entry p s = .ok () t) :
    Effect s t p addr dst len r := by
  have receipt := BankWireResult.committed h (closePath h size ix) ok
  have orig := And.intro receipt.invocation.owner receipt.invocation.margin
  obtain ⟨out,host,frame⟩ := receipt.output
  have contract := (OwnerContract.retire_iff ..).mp host
  have ms := (inputs receipt.invocation).1.size
  have clear := ((BankPolicy.retiring).mp ⟨_,contract⟩).2.1
  have active := contract.1
  obtain ⟨_,kind,flat,cash,children,k,inc,eq⟩ := contract
  have step : Venue.Owner.closeMargin (second s p addr dst) = some out :=
    Venue.Owner.retireMargin.mpr ⟨kind,(OwnerContract.clear_iff _).mpr flat,cash,children,k,inc,
      (List.cons.inj (List.cons.inj (Prod.mk.inj eq).1).2).1⟩
  obtain ⟨flag,_,width,rev,_,dead,keep⟩ := OwnerFrame.closedMargin ms step
  have back : second t p addr dst = out := by
    obtain ⟨_,_,_,_,_,_,data⟩ := Venue.Owner.retireMargin.mp step
    exact BankReadback.secondData (width.trans ms.symm) ⟨_,data⟩ frame
  subst out
  have old := balances h.wire orig
  have new := balances receipt.frame.serialized orig
  have off : BankExit.Retired (second s p addr dst) (second t p addr dst) :=
    ⟨flag,rev,clear,BankExit.stillEmpty clear keep⟩
  refine ⟨BankPair.flags.mp active.1,BankPair.writable.mp active.2.1,receipt,?_,
    old.1.trans new.1.symm,old.2.trans new.2.symm,frame,off,(stale off).2,disabled flag dead,
    stable off ms step⟩
  rw [receipt.frame.owner]
  exact (OwnerContract.retire_iff ..).mp host

end Program.BankRetireEffect
