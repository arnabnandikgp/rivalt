import CollectStamp

namespace Program.CollectStart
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
open CollectReset

/-! Initialize the visit set and all five accounting registers
directly from the program's start function. -/
structure Initialized (s y : SvmState) (ctx : Ptr) (c : RiskWire.Clock) (xs : List Raw) : Prop where
  view : View y ctx xs []
  time : Values y (ctx+40) c
  empty : CollectReset.Empty y ctx
  level : y.stackSp = s.stackSp
  trace : traceOf y = traceOf s
  keep : ∀ j : Ptr, j.toNat < ctx.toNat+24 ∨ ctx.toNat+160 ≤ j.toNat → y.mem j = s.mem j

variable {s y : SvmState} {ctx cursor count : Ptr} {xs : List Raw} {c : RiskWire.Clock}

theorem run (cap : count ≤ 64)
    (clock : getClock (ctx+40) (CollectStamp.fields s ctx cursor count) =
      .ok 0 (stamp (CollectStamp.fields s ctx cursor count) (ctx+40)))
    (reset : clear ctx (stamp (CollectStamp.fields s ctx cursor count) (ctx+40)) = .ok () y) :
    Collect.start ctx cursor count s = .ok () y := by
  have check : SolanaM.require (decide (count ≤ 64)) 6011 s = .ok () s :=
    (require_ok_iff ..).mpr ⟨decide_eq_true cap,rfl⟩
  have one : storeU64 ctx 24 count s = .ok () (s.writeU64 (ctx+24) count) := rfl
  have two : storeU64 ctx 32 0 (s.writeU64 (ctx+24) count) =
      .ok () ((s.writeU64 (ctx+24) count).writeU64 (ctx+32) 0) := rfl
  have three : storeU64 ctx 152 cursor ((s.writeU64 (ctx+24) count).writeU64 (ctx+32) 0) =
      .ok () (CollectStamp.fields s ctx cursor count) := rfl
  rw [Collect.start,CollectSequence.bind check,CollectSequence.bind one,CollectSequence.bind two,
    CollectSequence.bind three,CollectSequence.bind clock]
  have accept (w : SvmState) : Owner.check ((0:UInt64) == 0) w = .ok () w := rfl
  rw [CollectSequence.bind (accept _)]
  unfold clear at reset
  exact reset

theorem start (table : Table s cursor xs) (size : count.toNat = xs.length)
    (unique : (xs.map (·.account.key)).Nodup) (cap : xs.length ≤ 64)
    (lo : s.stackSp.toNat ≤ ctx.toNat) (limit : ctx.toNat+160 ≤ 0x400000000)
    (align : ctx.toNat%8 = 0) (slot : s.slot.toNat = c.slot)
    (now : s.unixTimestamp.toBitVec.toInt = c.time) :
    ∃ y, Collect.start ctx cursor count s = .ok () y ∧ Initialized s y ctx c xs ∧
      y.readU64 (ctx+152) = cursor := by
  let t := CollectStamp.fields s ctx cursor count
  let u := stamp t (ctx+40)
  have place := CollectStamp.place limit align
  have pos : (ctx+40).toNat = ctx.toNat+40 := u64_add_ofNat_toNat_noWrap (k := 40) (by omega)
  obtain ⟨header,first⟩ := CollectStamp.stored s cursor count limit
  obtain ⟨clock,data⟩ := ObserveTime.read (s := t) (c := c) place slot now
  obtain ⟨y,op,post⟩ := cleared u ctx limit
  have same (j : Ptr) (ex : j.toNat < ctx.toNat+40 ∨ ctx.toNat+152 ≤ j.toNat) :
      y.mem j = t.mem j := by
    rw [post.keep j (by omega)]
    rcases ex with low | high
    · exact CollectStamp.clockLow place t j (by omega)
    · exact data.keep j (by omega)
  have frame (j : Ptr) (ex : j.toNat < ctx.toNat+24 ∨ ctx.toNat+160 ≤ j.toNat) :
      y.mem j = s.mem j := (same j (by omega)).trans (first j ex)
  have kept := header.later limit same
  have bound : count ≤ 64 := UInt64.le_iff_toNat_le.mpr (size.symm ▸ cap)
  have level : y.stackSp = s.stackSp := post.level
  refine ⟨y,run bound clock op,⟨⟨by rw [level];exact lo,limit,?_,?_,cap,unique,?_,by simp⟩,
    ?_,post.cleared,level,post.trace,frame⟩,kept.start⟩
  · rw [kept.start];exact unchanged (fun j ge => frame j (.inr (by omega))) table
  · rw [kept.size];exact size
  · rw [kept.unused];exact CollectTracked.empty xs
  · exact data.data.preserved place.fits (fun j _ lt => post.keep j (.inl (by omega)))

end Program.CollectStart
