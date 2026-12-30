import ReleaseSlot

namespace Program.ReleaseQuote
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage Portfolio
open CollectProgress CollectView WideMemory FundBuffer ReleaseSlot

/-! An isolated release has one prepared row, zero previous debt and
the position's own key. The account lookup may update the used mask. -/
def total (x : Row) := (debt [x]).toNat

structure Before (s : SvmState) (ctx pp row lp : Ptr) (p : Raw) (x : Row) (f : Custody.State) (n : Nat) : Prop where
  below : s.stackSp.toNat ≤ ctx.toNat
  gap : ctx.toNat+160 ≤ row.toNat
  image : BytesAt s pp p.data
  size : p.data.length = 157
  owner : Source s (s.readU64 (ctx+16)) (asBytes p.account.key)
  keyLo : row.toNat+80 ≤ (s.readU64 (ctx+16)).toNat
  keyHi : (s.readU64 (ctx+16)).toNat+32 ≤ pp.toNat
  high : pp.toNat+157 ≤ lp.toNat
  cell : SlotData s row x
  quote : CollectQuote.Inputs s ctx row lp (total x) 0 (due x).toNat f
  market : x.market = UInt32.ofNat (Wire.read p.data 53 4)
  leg : x.leg = Venue.Release.leg p
  space : n ≤ s.stackSp.toNat

variable {s t : SvmState} {ctx pp row lp acc : Ptr} {p pool : Raw} {x : Row}
    {f : Custody.State} {e : Env} {domain : Key}

theorem move (h : Before s ctx pp row lp p x f 368) (fr : Effect s t ctx 104)
    (fit : lp.toNat+68 ≤ 2^64) :
    Before t ctx pp row lp p x f 264 := by
  have room : 264 ≤ t.stackSp.toNat := by have := h.space;have := fr.level;omega
  have lo := h.below
  have gap := h.gap
  have low := h.keyLo
  have hi := h.keyHi
  have bound := h.high
  have size := h.size
  have level := fr.level
  have word (a : Ptr) (i : Nat) (before : ctx.toNat+40 ≤ a.toNat+i) (endAt : a.toNat+i+8 ≤ 2^64) :
      t.readU64 (a+UInt64.ofNat i) = s.readU64 (a+UInt64.ofNat i) := by
    have pos : (a+UInt64.ofNat i).toNat = a.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun j ge _ => fr.keep j (by omega) (by omega))
  have wide (a : Ptr) (i : Nat) (before : ctx.toNat+40 ≤ a.toNat+i) (endAt : a.toNat+i+16 ≤ 2^64) :
      value t (a+UInt64.ofNat i) = value s (a+UInt64.ofNat i) := by
    have pos : (a+UInt64.ofNat i).toNat = a.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
    exact unchanged (by unfold Fits;omega) (fun j ge _ => fr.keep j (by omega) (by omega))
  have addr : (ctx+16).toNat = ctx.toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have ptr : t.readU64 (ctx+16) = s.readU64 (ctx+16) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => fr.keep j (by omega) (by omega))
  have d := h.cell
  have q := h.quote
  have debt := wide row 48 (by omega) (by omega)
  have cp : value t row = value s row :=
    unchanged (by unfold Fits;omega) (fun j ge _ => fr.keep j (by omega) (by omega))
  refine ⟨by omega,gap,FundEvent.move h.image (fun j ge _ => fr.keep j (by omega) (by omega)),size,
    ?_,by rw [ptr];exact low,by rw [ptr];exact hi,bound,
    ⟨cp.trans d.checkpoint,(wide row 16 (by omega) (by omega)).trans d.trade,
      (wide row 32 (by omega) (by omega)).trans d.funding,debt.trans d.debt⟩,
    ⟨debt.trans q.due,(wide ctx 80 (by omega) (by omega)).trans q.sum,
      ⟨(wide ctx 128 (by omega) (by omega)).trans q.prev.ticks,?_⟩,
      ⟨?_,(word lp 52 (by omega) (by omega)).trans q.alloc.fees,?_⟩,
      q.backed,q.cash,q.bounds,q.pos⟩,h.market,h.leg,room⟩
  · rw [ptr]
    exact ⟨FundEvent.move h.owner.image (fun j ge _ => fr.keep j (by omega) (by omega)),by omega⟩
  · exact (congrArg UInt64.toNat (word ctx 144 (by omega) (by omega))).trans q.prev.charged
  · exact (congrArg (fun n : Ptr => n.toNat + CollectCharge.billed 0)
      (word lp 44 (by omega) (by omega))).trans q.alloc.active
  · exact (congrArg UInt64.toNat (word lp 60 (by omega) (by omega))).trans q.alloc.settlement

end Program.ReleaseQuote
