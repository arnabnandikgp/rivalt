import LaneCashInvoice

namespace Program.LaneCashAttach
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashPlan (AccountsPaid out)
open CollectPoolLocator (Layout)
open LaneCashWire (Accounts money)
open Governance (asBytes)
open LaneCashProvisional (Shape root slot ms ps)
open LaneCashPacked (Packed)
open LaneCashClaimTerms (Terms)
open Portfolio (Row due valid)
open LaneCashBank (Result spent)
variable {s t : SvmState} {ctx ip : Ptr} {D : Layout} {rows : List Raw} {used : List Key}
    {seq : Ptr} {ac : Accounts} {x : Portfolio.Row} {y : LaneCashMove.Funds} {m r : Ptr}
    {pair : Option AccountsPaid} {plan : LaneCashPlan.Plan} {older : List Key} {keyPtr : Ptr}

structure Bounds (D : Layout) (ctx m ip r keyPtr : Ptr) : Prop where
  low : ctx.toNat+472 ≤ 0x400000000
  start : 0x400000000 ≤ m.toNat
  mid : m.toNat+1698 ≤ keyPtr.toNat
  key : keyPtr.toNat+32 ≤ ip.toNat
  last : ip.toNat+157 ≤ r.toNat
  endAt : r.toNat+124 ≤ D.base

structure Before (D : Layout) (s : SvmState) (ctx m ip r keyPtr : Ptr) (ac : Accounts)
    (x : Row) (y : LaneCashMove.Funds) (used : List Key) : Prop where
  bounds : Bounds D ctx m ip r keyPtr
  room : 496 ≤ s.stackSp.toNat
  below : s.stackSp.toNat ≤ ctx.toNat
  shape : Shape ac
  ptr : s.readU64 (ctx+16) = keyPtr
  key : BytesAt s keyPtr (asBytes ac.position.account.key)
  record : BytesAt s r ac.execution.data
  margin : BytesAt s m (root ac (out ac x y none used)).data
  position : BytesAt s ip (slot ac (out ac x y none used)).data
  packed : Packed s ctx x ac
  bill : LaneCashReads.Bill s ctx (due x).toNat (money ac).fraction

theorem cost (plan : LaneCashPlan.Plan) : spent plan ≤ 200 := by
  unfold spent
  split <;> decide

theorem build (h : Before D s ctx m ip r keyPtr ac x y used)
    (ok : valid x) (terms : Terms ac (out ac x y pair used))
    (paid : Result D s t ctx rows (out ac x y pair used) older seq) :
    LaneCashClaimFrame.Inputs t ctx m ip r seq ac x y pair used := by
  obtain ⟨low,start,mid,key,last,endAt⟩ := h.bounds
  have depth := paid.depth
  have debit := cost (out ac x y pair used)
  have room := h.room
  have below := h.below
  have fixed (j : Ptr) (lo : m.toNat ≤ j.toNat) (hi : j.toNat < D.base) : t.mem j = s.mem j :=
    paid.below j (by omega) hi (.inr (by omega))
  have off : (ctx+16).toNat = ctx.toNat+16 := u64_add_ofNat_toNat_noWrap (k:=16) (by omega)
  have ptr : t.readU64 (ctx+16) = keyPtr :=
    (MemBytes.readU64_of_mem_eq (by omega) (fun j _ _ =>
      paid.below j (by omega) (by omega) (.inl (by omega)))).trans h.ptr
  have row := LaneCashPacked.keep (t:=t) h.packed (by omega)
    (fun j _ _ => paid.below j (by omega) (by omega) (.inr (by omega)))
  refine ⟨terms,ok,paid.posted,row,by omega,by omega,by omega,⟨?_,by omega,by omega⟩,
    ⟨?_,by omega⟩,⟨?_,by omega⟩,?_⟩
  · rw [ptr]
    refine ⟨FundEvent.move h.key ?_,by omega⟩
    intro j ge lt
    rw [asBytes,width] at lt
    exact fixed j (by omega) (by omega)
  · exact FundEvent.move h.margin (fun j ge lt => fixed j ge (by rw [ms h.shape] at lt;omega))
  · exact FundEvent.move h.position (fun j _ lt =>
      fixed j (by omega) (by rw [ps h.shape] at lt;omega))
  · exact FundEvent.move h.record (fun j _ lt =>
      fixed j (by omega) (by rw [h.shape.execution] at lt;omega))

end Program.LaneCashAttach
