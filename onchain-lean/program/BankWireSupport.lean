import BankWireResult

namespace Program.BankWireSupport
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
open BankWireResult BankWireAction OwnerRetire

include h in
theorem closePath (size : 8 ≤ len)
    (tag : (message s p [a,d] len).take 8 = closeTag) :
    Supported s p a d len r 8 closeTag :=
  ⟨BankWirePair.close h.wire h.aligned.below size tag,fun l valid => retirement l valid tag⟩

include h in
theorem grantPath (size : 49 ≤ len)
    (tag : (message s p [a,d] len).take 8 = OwnerGrant.tag) :
    Supported s p a d len r 49 ((message s p [a,d] len).take 49) :=
  ⟨BankWirePair.grant h.wire h.aligned.below size tag,fun l valid => delegation l valid size tag⟩

def Refused (s : SvmState) (p : Ptr) :=
  ∃ code u, OwnerWire.entry p s = .err code u ∧ traceOf u = traceOf s ∧
    OwnerReceipt.visible s (OwnerWire.entry p s) = s

theorem refused (path : Supported s p a d len r width data)
    (no : ¬ GovernProof.Success (OwnerWire.entry p s)) : Refused s p := by
  obtain ⟨code,u,err,visible⟩ := BankShape.rollback (s := s) no
  have trace : observed (OwnerWire.entry p s) = traceOf s := by
    rw [path.1]
    exact BankWireHeader.pair (accPtr p [a,d] 0) (accPtr p [a,d] 1)
      (OwnerPair.program p [a,d] len) (OwnerPair.message p [a,d]) width s
  rw [err] at trace
  exact ⟨code,u,err,trace,visible⟩

theorem envelope (o m : Raw) (tag : data.take 8 = closeTag) :
    OwnerEnvelope.arguments [o,m] data = closeTag := by
  simp [OwnerEnvelope.arguments,tag,closeTag]

theorem mandate (o m : Raw) (tag : data.take 8 = OwnerGrant.tag) :
    OwnerEnvelope.arguments [o,m] data = data.take 49 := by
  simp [OwnerEnvelope.arguments,tag,OwnerGrant.tag]

end Program.BankWireSupport
