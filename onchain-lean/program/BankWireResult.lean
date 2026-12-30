import BankWireAction

namespace Program.BankWireResult
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankPair BankWire BankCalls
variable {xs : List SerializedAccSpec} {r : Runtime} {keys : Nat → Key}
    {a d : SerializedAccSpec} {q width : Ptr} {o m : Raw} {data : Bytes}
    (wire : ValidSerializedInput s p [a,d] len)
    (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
open BankWirePair OwnerAdmission
variable (h : Context s p a d len r) (link : Invocation s p a d len r)
    (init : OwnerPair.Initialized r (first s p a d) (second s p a d))
open BankWirePrepared OwnerRetire

def Supported (s : SvmState) (p : Ptr) (a d : SerializedAccSpec) (len : Ptr)
    (r : Runtime) (width : Ptr) (args : Bytes) :=
  OwnerWire.entry p s = call p a d len width s ∧
  (Invocation s p a d len r → OwnerPair.Initialized r (first s p a d) (second s p a d) →
    Matches s p [a,d] r (clock s) (first s p a d) (second s p a d) args
      (call p a d len width s))

structure Receipt (s t : SvmState) (p : Ptr) (a d : SerializedAccSpec) (len : Ptr)
    (r : Runtime) (args : Bytes) : Prop where
  invocation : Invocation s p a d len r
  quiet : traceOf t = traceOf s
  frame : BankPreserve.Preserved s t p a d len
  output : ∃ out, Membership.dispatch r (clock s) args [first s p a d,second s p a d] =
    some ([first s p a d,out],[]) ∧ OwnerOutput.Effects s t (OwnerEntry.parent p [a,d]) out

variable (path : Supported s p a d len r width data)
include h path

theorem committed (ok : OwnerWire.entry p s = .ok () t) : Receipt s t p a d len r data := by
  rw [path.1] at ok
  obtain ⟨inv,init⟩ := required h ok
  have matchHost := path.2 inv init
  rw [ok] at matchHost
  obtain ⟨out,receipt,effect,_⟩ := matchHost.2.2
  have contract := (OwnerContract.committed ..).mp receipt
  exact ⟨inv,matchHost.1,BankPreserve.pair inv effect,out,
    (OwnerContract.dispatch_iff ..).mpr contract,effect⟩

theorem accepted {result : List Raw × List Bytes} (distinct : a.isDup = false ∧ d.isDup = false)
    (host : Membership.dispatch r (clock s) data [first s p a d,second s p a d] = some result) :
    GovernProof.Success (OwnerWire.entry p s) := by
  have contract := (OwnerContract.dispatch_iff ..).mp host
  have ma : Venue.Owner.margin r (first s p a d) (second s p a d) = true := by
    by_cases yes : Venue.Owner.margin r (first s p a d) (second s p a d) = true
    · exact yes
    unfold Membership.dispatch at host
    split at host
    · contradiction
    simp [Venue.Owner.dispatch,yes,guard,Alternative.failure] at host
  have sz := OwnerBook.marginSize ma
  change (bytes s _ d.dataLen.toNat).length = 1698 at sz
  rw [BankWire.length] at sz
  have l := invocation h distinct.1 distinct.2 sz
  have actual := path.2 l (OwnerPairSpec.host (by rw [host];rfl))
  rw [path.1]
  cases step : call p a d len width s with
  | ok v t => exact ⟨t,by cases v;rfl⟩
  | err code u =>
    rw [step] at actual
    exact False.elim ((OwnerContract.refused ..).mp actual.2.2.1 ⟨_,contract⟩)

end Program.BankWireResult
