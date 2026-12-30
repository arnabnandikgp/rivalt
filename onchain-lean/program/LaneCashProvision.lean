import LaneCashAttach

namespace Program.LaneCashProvision
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashBacking (Allocation)
open LaneCashPlan (out)
open CollectPoolLocator (Layout)
open LaneCashWire (Accounts money)
open Governance (asBytes)
open LaneCashProvisional (Shape ms ps)
open LaneCashBank (outside)
open LaneCashAttach (Bounds Before)
variable {s t u : SvmState} {ctx ip : Ptr} {a : Allocation} {D : Layout} {used : List Key}
    {ac : Accounts} {x : Portfolio.Row} {y : LaneCashMove.Funds} {m r b : Ptr} {keyPtr : Ptr}

structure Original (D : Layout) (s : SvmState) (ctx m ip r keyPtr : Ptr) (ac : Accounts) : Prop where
  bounds : Bounds D ctx m ip r keyPtr
  room : 608 ≤ s.stackSp.toNat
  below : s.stackSp.toNat ≤ ctx.toNat
  shape : Shape ac
  ptr : s.readU64 (ctx+16) = keyPtr
  key : BytesAt s keyPtr (asBytes ac.position.account.key)
  record : BytesAt s r ac.execution.data
  margin : BytesAt s m ac.margin.data
  position : BytesAt s ip ac.position.data

variable (original : Original D s ctx m ip r keyPtr ac)
    (outcome : LaneCashReleased.Output s t ctx x (money ac))
include original outcome

theorem fixed (j : Ptr) (above : ctx.toNat+472 ≤ j.toNat) : t.mem j = s.mem j := by
  have below := original.below
  exact outcome.keep j (by omega) (by omega) (by omega) (by omega) (by omega)

theorem debitInput : LaneCashDebit.Input t ctx m ip ac := by
  obtain ⟨lo,start,mid,key,last,_⟩ := original.bounds
  exact ⟨original.shape,FundEvent.move original.margin (fun j _ _ => fixed original outcome j (by omega)),
    FundEvent.move original.position (fun j _ _ => fixed original outcome j (by omega)),
    by omega,by omega⟩

theorem before (write : LaneCashDebit.Effect t u m ip ac (out ac x y none used)) :
    Before D u ctx m ip r keyPtr ac x y used := by
  obtain ⟨lo,start,mid,key,last,endAt⟩ := original.bounds
  have room := original.room
  have depth := outcome.level
  have level := write.level
  have below := original.below
  have outside (j : Ptr) (a : j.toNat < m.toNat ∨ m.toNat+1698 ≤ j.toNat)
      (b : j.toNat < ip.toNat ∨ ip.toNat+157 ≤ j.toNat) : u.mem j = t.mem j :=
    write.accounts.frame j (by rw [ms original.shape];unfold inSpanNat;omega)
      (by rw [ps original.shape];unfold inSpanNat;omega)
  have hold (j : Ptr) (hi : j.toNat < ctx.toNat+472) : u.mem j = t.mem j :=
    outside j (by omega) (by omega)
  have off : (ctx+16).toNat = ctx.toNat+16 := u64_add_ofNat_toNat_noWrap (k:=16) (by omega)
  have cost : (ctx+144).toNat = ctx.toNat+144 := u64_add_ofNat_toNat_noWrap (k:=144) (by omega)
  have ptr : u.readU64 (ctx+16) = s.readU64 (ctx+16) := by
    apply MemBytes.readU64_of_mem_eq (by omega)
    intro j ge lt
    exact (hold j (by omega)).trans
      (outcome.keep j (by omega) (by omega) (by omega) (by omega) (by omega))
  have debit : u.readU64 (ctx+144) = t.readU64 (ctx+144) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j _ _ => hold j (by omega))
  have packed := LaneCashPacked.keep (t:=u) (LaneCashPacked.released outcome) (by omega)
    (fun j _ _ => hold j (by omega))
  refine ⟨original.bounds,by rw [level];omega,by rw [level];omega,original.shape,ptr.trans original.ptr,?_,?_,
    write.accounts.left,write.accounts.right,packed,by rw [debit];exact outcome.cost,
    packed.position.debt,packed.dust⟩
  · apply FundEvent.move original.key
    intro j ge lt
    rw [asBytes,width] at lt
    exact (outside j (by omega) (by omega)).trans (fixed original outcome j (by omega))
  · apply FundEvent.move original.record
    intro j ge lt
    exact (outside j (by omega) (by omega)).trans (fixed original outcome j (by omega))

end Program.LaneCashProvision
