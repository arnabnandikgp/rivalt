import CollectCross

namespace Program.CollectReset
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open CollectSearch CollectLookup CollectMask OwnerEvents GovernInput
open CollectTable
open CollectView
open CollectVisit CollectSelected Governance
open CollectPath
open CollectSequence
open CollectState
open CollectRiskFind CollectSerialized CollectPortfolio
open CollectSite Portfolio WideMemory
open WideDivide (pack)
open CollectProgress
open CollectSlot
open CollectGroup
open CollectRows
open CollectPrefix
open ObserveTime

/-! Clear debt, requirement, loss and paid debt before the account
walk. The last word is the paid prefix in whole atoms. -/
def clear (ctx : Ptr) : SolanaM Unit := do
  Wide.set (ctx+80) 0 0
  Wide.set (ctx+96) 0 0
  Wide.set (ctx+112) 0 0
  Wide.set (ctx+128) 0 0
  storeU64 ctx 144 0

structure Empty (s : SvmState) (ctx : Ptr) : Prop where
  sums : StoredSums s ctx zero
  prefixPaid : value s (ctx+128) = 0
  charged : s.readU64 (ctx+144) = 0

structure Reset (s t : SvmState) (ctx : Ptr) : Prop where
  cleared : Empty t ctx
  keep : ∀ j : Ptr, j.toNat < ctx.toNat+80 ∨ ctx.toNat+152 ≤ j.toNat → t.mem j = s.mem j
  level : t.stackSp = s.stackSp
  trace : traceOf t = traceOf s

theorem cleared (s : SvmState) (ctx : Ptr) (limit : ctx.toNat+160 ≤ 0x400000000) :
    ∃ y, clear ctx s = .ok () y ∧ Reset s y ctx := by
  have p : (ctx+80).toNat = ctx.toNat+80 := u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
  have q : (ctx+96).toNat = ctx.toNat+96 := u64_add_ofNat_toNat_noWrap (k := 96) (by omega)
  have r : (ctx+112).toNat = ctx.toNat+112 := u64_add_ofNat_toNat_noWrap (k := 112) (by omega)
  have w : (ctx+128).toNat = ctx.toNat+128 := u64_add_ofNat_toNat_noWrap (k := 128) (by omega)
  have v : (ctx+144).toNat = ctx.toNat+144 := u64_add_ofNat_toNat_noWrap (k := 144) (by omega)
  have fp : Fits (ctx+80) := by unfold Fits;omega
  have fq : Fits (ctx+96) := by unfold Fits;omega
  have fr : Fits (ctx+112) := by unfold Fits;omega
  have fw : Fits (ctx+128) := by unfold Fits;omega
  obtain ⟨a,da⟩ := WideMemory.set s _ 0 0 fp
  obtain ⟨b,db⟩ := WideMemory.set (put s (ctx+80) 0 0) _ 0 0 fq
  let t := put (put s (ctx+80) 0 0) (ctx+96) 0 0
  let u := put t (ctx+112) 0 0
  let x := put u (ctx+128) 0 0
  let y := x.writeU64 (ctx+144) 0
  obtain ⟨c,dc⟩ := WideMemory.set t _ 0 0 fr
  obtain ⟨d,dd⟩ := WideMemory.set u _ 0 0 fw
  have last : storeU64 ctx 144 0 x = .ok () y := rfl
  have keep (j : Ptr) (ex : j.toNat < ctx.toNat+144 ∨ ctx.toNat+152 ≤ j.toNat) :
      y.mem j = x.mem j := MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)
  have same (j : Ptr) (f : Fits j) (endPos : j.toNat+16 ≤ ctx.toNat+144) :
      value y j = value x j := WideMemory.unchanged f (fun idx _ lt => keep idx (by omega))
  refine ⟨y,?_,⟨⟨?_,?_,?_⟩,?_,SvmState.readU64_writeU64_same ..⟩,?_,rfl,rfl⟩
  · exact (bind_ok_iff ..).mpr ⟨(),_,a,(bind_ok_iff ..).mpr ⟨(),_,b,
      (bind_ok_iff ..).mpr ⟨(),_,c,(bind_ok_iff ..).mpr ⟨(),_,d,last⟩⟩⟩⟩
  · exact (same _ fp (by omega)).trans ((dd.other fp (.inr (by omega))).trans
      ((dc.other fp (.inr (by omega))).trans ((db.other fp (.inr (by omega))).trans da.eq)))
  · exact (same _ fq (by omega)).trans ((dd.other fq (.inr (by omega))).trans
      ((dc.other fq (.inr (by omega))).trans db.eq))
  · exact (same _ fr (by omega)).trans ((dd.other fr (.inr (by omega))).trans dc.eq)
  · exact (same _ fw (by omega)).trans dd.eq
  · intro j ex
    exact (keep j (by omega)).trans ((dd.keep _ (by unfold WideMemory.Outside inSpanNat;omega)).trans
      ((dc.keep _ (by unfold WideMemory.Outside inSpanNat;omega)).trans
       ((db.keep _ (by unfold WideMemory.Outside inSpanNat;omega)).trans
         (da.keep _ (by unfold WideMemory.Outside inSpanNat;omega)))))

end Program.CollectReset
