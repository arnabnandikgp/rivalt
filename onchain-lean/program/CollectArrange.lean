import CollectMarket

namespace Program.CollectArrange
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open CollectSearch CollectLookup CollectMask OwnerEvents GovernInput
open CollectTable
open CollectView
open CollectVisit CollectSelected Governance
open CollectPath

/-! Reuse only bytes below the market key for the risk descriptor.
The state lookup has already moved the stack down another 40 bytes. -/
def args (s : SvmState) (slot d b : Ptr) :=
  let u := (s.writeU64 (b+48) 0x616e735f6b736972).writeU8 (b+56) 112
  let v := OwnerScratch.pair u b 0 (b+48) 9
  let w := OwnerScratch.pair v b 16 (AccountView.dataPtr d+10) 2
  OwnerScratch.pair w b 32 slot 4

variable {s t u : SvmState} {slot d b ctx : Ptr} {k : Key} {n : Nat}
    {xs : List Raw} {used : List Key}

theorem run (s : SvmState) (slot d b : Ptr) :
    setup slot d b s = .ok () (args s slot d b) := rfl

theorem keep (s : SvmState) (slot d : Ptr) (fit : b.toNat+64 < 2^64) (j : Ptr)
    (above : b.toNat+64 ≤ j.toNat) : (args s slot d b).mem j = s.mem j := by
  have pos : (b+64).toNat = b.toNat+64 := u64_add_ofNat_toNat_noWrap (k := 64) fit
  have pre : OwnerScratch.Below {s with stackSp := b+64} {s with stackSp := b} b :=
    ⟨rfl,fun _ _ => rfl⟩
  have lim : ({s with stackSp := b+64}).stackSp.toNat = b.toNat+64 := pos
  have a := OwnerScratch.writeWord pre 48 0x616e735f6b736972
    (by rw [lim,show (48:Ptr).toNat = 48 by rfl];omega)
  have y := GovernLookup.writeByte a 56 112 (by rw [lim,show (56:Ptr).toNat = 56 by rfl];omega)
  have z := OwnerScratch.writePair y 0 (b+48) 9 (by rw [lim,UInt64.toNat_zero];omega)
  have w := OwnerScratch.writePair z 16 (AccountView.dataPtr d+10) 2
    (by rw [lim,show (16:Ptr).toNat = 16 by rfl];omega)
  have last := OwnerScratch.writePair w 32 slot 4 (by rw [lim,show (32:Ptr).toNat = 32 by rfl];omega)
  exact last.keep j (by rw [lim];exact above)

theorem view (v : View s ctx xs used) (lev : t.stackSp = s.stackSp)
    (above : ∀ j : Ptr, ctx.toNat ≤ j.toNat → t.mem j = s.mem j) :
    View t ctx xs used := by
  have h := v.hi
  have word (off : Ptr) (lt : off.toNat ≤ 152) :
      t.readU64 (ctx+off) = s.readU64 (ctx+off) := by
    have pos : (ctx+off).toNat = ctx.toNat+off.toNat := u64_add_toNat_noWrap (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun j ge _ => above _ (by omega))
  have hi : Stable s t := fun j ge => above _ (by omega)
  refine ⟨by rw [lev];exact v.lo,h,?_,?_,v.cap,v.distinct,?_,v.known⟩
  · rw [word 152 (by decide)]
    exact unchanged hi v.tab
  · rw [word 24 (by decide)];exact v.size
  · rw [word 32 (by decide)];exact v.tracked

theorem ready (slot d : Ptr) (v : View t ctx xs used) (fr : Effect s t ctx n)
    (fit : b.toNat+64 ≤ s.stackSp.toNat) (lo : s.stackSp.toNat ≤ ctx.toNat)
    (key : Address.Stored t (b+64) k) :
    let y := args t slot d b
    View y ctx xs used ∧ Effect s y ctx n ∧ Address.Stored y (b+64) k := by
  intro y
  have limit := s.stackSp.toNat_lt
  have pos : (b+64).toNat = b.toNat+64 := u64_add_ofNat_toNat_noWrap (k := 64) (by omega)
  have kept := keep t slot d (b := b) (by omega)
  exact ⟨view v rfl (fun j ge => kept _ (by omega)),
    ⟨fr.level,fun j ge dis => (kept j (by omega)).trans (fr.keep j ge dis),fr.trace⟩,
    ⟨key.above,FundEvent.move key.bytes (fun j ge _ => kept j (by omega))⟩⟩

end Program.CollectArrange
