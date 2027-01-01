import CrossDeficitStage
import CrossDeficitEvents
import CrossDeficitPrepare
import CollectLogLevel

namespace Program.CrossDeficitNotify
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}
open CrossDeficitPlan (Track fresh first next addMarket)
variable {acc : Track} {ls : List Nat} {space : Nat}
open CrossDeficitVisible (View)
open CrossDeficitInsert (Table)
open CrossDeficitHold (hold gate insert)
open CollectSequence (bind)
variable {s t u : SvmState} {ctx session a r : Ptr}
open CrossDeficitVisible (write)
open CrossDeficitStorage (candidate notify)
open CrossDeficitVector (Written)
variable {p len : Ptr}
open FundBuffer (Source)
open CrossDeficitEventSource (identity Updated)
open CrossDeficitPlan (changed)
open WideMemory (value Fits Stored)
open WideDivide (pack)
open CrossDeficitPrepare (net)
variable {d q k : Ptr}

def payload (buf q k d r : Ptr) : SolanaM Unit := do
  let a := buf+16
  memcpy (a+9) (q+42) 40
  memcpy (a+49) k 4
  storeU8 a 53 1
  memcpy (a+54) d 16
  memcpy (a+70) (r+213) 1
  memcpy (a+71) (r+222) 8
  memcpy (a+79) (r+214) 8
  memcpy (a+87) (r+230) 8
  sysLogData buf 1

theorem stable (buf q k d r : Ptr) : CollectLogLevel.Stable (payload buf q k d r) := by
  unfold payload
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) fun _ => ?_
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) fun _ => ?_
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) fun _ => ?_
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) fun _ => ?_
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) fun _ => ?_
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) fun _ => ?_
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) fun _ => ?_
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) fun _ => ?_
  intro s x t h
  cases h
  rfl

theorem depth (h : gate q k d r s = .ok () t) : t.stackSp = s.stackSp-112 := by
  have head : gate q k d r = (do
      let buf ← FundBuffer.header 112 95 0x5dffb8505b65ec69
      payload buf q k d r : SolanaM Unit) := by
    simp only [gate,FundBuffer.header,Owner.seed,GovernRole.assoc]
    rfl
  rw [head,bind_ok_iff] at h
  obtain ⟨buf,u,hdr,body⟩ := h
  rw [stable _ _ _ _ _ _ _ _ body]
  simp only [FundBuffer.header,Owner.seed,Bind.bind,SolanaM.bind,stackAlloc,rawStackAlloc,
    storeU64,rawStoreU64,storeU8,rawStoreU8,Pure.pure,SolanaM.pure] at hdr
  cases hdr
  rfl

theorem preserve {ys : Bytes} {v : Nat} (h : Source s q ys) (change : Stored s t d v)
    (lower : d.toNat+16 ≤ q.toNat) : Source t q ys :=
  ⟨FundEvent.move h.image (fun j ge _ => change.keep j (by
    unfold WideMemory.Outside inSpanNat;omega)),by rw [change.level];exact h.above⟩

structure Images (s : SvmState) (ctx session a r : Ptr) (b : Bundle) (x : Item) : Prop where
  id : Source s (dataPtr session+42) (identity b)
  market : Source s a (encode 4 (mid x))
  risk : Source s (dataPtr r) (changed x.risk.raw)
  amount : value s (ctx+112) = pack (net x)
  sp : s.stackSp.toNat ≤ ctx.toNat
  room : 112 ≤ s.stackSp.toNat
  above : ctx.toNat+256 ≤ (dataPtr session+42).toNat
  slot : ctx.toNat+256 ≤ a.toNat
  snap : ctx.toNat+256 ≤ (dataPtr r).toNat
  len : x.risk.raw.data.length = 243
  wide : 103 ≤ b.s.raw.data.length

theorem issued (im : Images s ctx session a r b x)
    (ok : PlacementPreview.sound x.leg = true) (owed : 0 < debt x) :
    ∃ u t, notify ctx session a r s = .ok () t ∧
      Stored s u (ctx+112) (debt x) ∧ GovernEmit.Emits u t (CrossDeficitPlan.gate b x) ∧
      t.stackSp.toNat + 112 = s.stackSp.toNat := by
  have := im.above
  have := im.slot
  have := im.snap
  have := im.sp
  have := im.room
  have := a.toNat_lt
  have pos : (ctx+112).toNat = ctx.toNat+112 := u64_add_ofNat_toNat_noWrap (k:=112) (by omega)
  have fit : Fits (ctx+112) := by unfold Fits;omega
  obtain ⟨u,op,out⟩ := CrossDeficitPrepare.amount ok im.amount owed fit
  have amount : Source u (ctx+112) (encode 16 (debt x)) := by
    have data := WideMemory.bytes u (ctx+112) fit
    rw [out.eq] at data
    exact ⟨data,by rw [out.level];omega⟩
  have risk := CrossDeficitEventSource.updated (preserve im.risk out (by omega)) im.len
  obtain ⟨t,run,emits⟩ := CrossDeficitEvents.recorded
    (preserve im.id out (by omega)) (preserve im.market out (by omega)) amount risk
    im.wide (by rw [out.level];omega)
  refine ⟨u,t,?_,out,emits,?_⟩
  · rw [notify,bind op]
    exact run
  · rw [depth run,out.level,u64_sub_toNat_noWrap (by exact im.room),
      show (112:Ptr).toNat = 112 by rfl]
    omega

end Program.CrossDeficitNotify
