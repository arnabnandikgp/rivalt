import LaneCashTopUp

namespace Program.LaneCashReplica
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPlan (Plan)
open LaneCashOutcome (position)
open LaneCashProvisional (ps Shape)
open LaneEndField (len)
open LaneCashClaimBody (values)
open OwnerBytes (Span)
variable {s t : SvmState} {ctx m ip r l b n : Ptr} {a : Accounts} {src dst : Ptr} {plan : Plan}

def EqualFields (s : SvmState) (ctx ip : Ptr) :=
  ∀ i : Nat, i < 48 → s.mem (ctx+160+UInt64.ofNat i) = s.mem (ip+81+UInt64.ofNat i)

theorem span (low : ctx.toNat+472 ≤ ip.toNat) (fit : ip.toNat+157 ≤ 2^64) :
    Span (ctx+160) (ip+81) 48 ∧ Span (ip+81) (ctx+160) 48 := by
  have c : (ctx+160).toNat = ctx.toNat+160 := u64_add_ofNat_toNat_noWrap (k:=160) (by omega)
  have p : (ip+81).toNat = ip.toNat+81 := u64_add_ofNat_toNat_noWrap (k:=81) (by omega)
  have n : (48:Ptr).toNat = 48 := rfl
  exact ⟨⟨by omega,by omega,by omega⟩,⟨by omega,by omega,by omega⟩⟩

theorem equal (h : Span dst src 48) (op : memcpy dst src 48 s = .ok () t)
    (i : Nat) (lt : i < 48) :
    t.mem (dst+UInt64.ofNat i) = t.mem (src+UInt64.ofNat i) := by
  rw [OwnerBytes.copyStep _ _ _ _ h] at op
  cases op
  have n : (48:Ptr).toNat = 48 := rfl
  have endAt := h.fromFit
  have apart := h.apart
  have off : (src+UInt64.ofNat i).toNat = src.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
  exact (OwnerBytes.inside s dst src 48 i lt).trans
    (OwnerBytes.outside s dst src 48 ‹Span dst src 48› _ (by unfold inSpanNat;omega)).symm

theorem withdrawal (low : ctx.toNat+472 ≤ ip.toNat) (fit : ip.toNat+157 ≤ 2^64)
    (op : LaneCash.withdraw ctx m ip l b r n s = .ok () t) : EqualFields t ctx ip := by
  rw [LaneCashDebit.parts,bind_ok_iff] at op
  obtain ⟨_,_,_,tail⟩ := op
  rw [bind_ok_iff] at tail
  obtain ⟨_,_,_,endOp⟩ := tail
  rw [LaneCashDebit.pay,bind_ok_iff] at endOp
  obtain ⟨_,_,_,finish⟩ := endOp
  rw [LaneCashCopy.finish,bind_ok_iff] at finish
  obtain ⟨_,_,_,copy⟩ := finish
  exact fun i hi => (equal (span low fit).2 copy i hi).symm

theorem image (h : Shape a) (im : BytesAt t ip (position a plan).data)
    (eq : EqualFields t ctx ip) (low : ctx.toNat+472 ≤ ip.toNat) :
    BytesAt t (ctx+160) (values plan) := by
  have endAt := ip.toNat_lt
  have c : (ctx+160).toNat = ctx.toNat+160 := u64_add_ofNat_toNat_noWrap (k:=160) (by omega)
  have len : (values plan).length = 48 := by simp [values,Cross.enc,width]
  have slice : ((position a plan).data.drop 81).take (values plan).length = values plan := by
    rw [← LaneCashProvisional.copied h]
    exact (overwrite _ _ _ (by rw [ps h,len];decide)).2.2.1
  refine ⟨by omega,?_⟩
  have data := Program.Output.slice (t:=t) (q:=ctx+160) im 81 (values plan).length
    (fun i hi => by rw [eq i (by omega),UInt64.ofNat_add,← UInt64.add_assoc];rfl)
  rw [slice] at data
  exact data

end Program.LaneCashReplica
