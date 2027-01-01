import FlatDefaultGap
import FlatDefaultPost
import FlatDefaultFunds

namespace Program.FlatDefaultEventInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open FlatDefaultWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open FundBuffer (Prefix Source headerBytes)
open EventBuffer (descriptor)
open Governance (field asBytes)
open AdlPermitRule (address)
open CollectSequence (bind)
open SweepFeesBuffer (constant octet)

open FlatDefaultData (Data Width)
open FlatDefaultRows (Rows changed)
open FlatDefaultSpace (Space)
open FlatDefaultRead (Journal)
open FlatDefaultFunds (Balances)

structure Sources (s : SvmState) (q : Slots) (b : Bundle) : Prop where
  domain : Source s (keyPtr q.d) (address b.d)
  market : Source s (dataPtr q.m+42) (mid b)
  epoch : Source s (dataPtr q.risk) (b.risk.raw.data)
  generation : Source s (dataPtr q.ip+129) (field b.ip.raw 129 8)
  position : Source s (keyPtr q.ip) (address b.ip)
  sequence : Source s (dataPtr q.r+108) (advance b.r 108)
  period : Source s (dataPtr q.j+116) (encode 8 (FlatDefaultRule.epoch b))
  source : Source s (keyPtr q.v) (address b.v)
  vault : Source s (keyPtr q.w) (address b.w)
  pending : Source s (dataPtr q.j+132) (encode 16 (pending b))
  pool : Source s (dataPtr q.pool+48) (encode 16 (available b+face b))
  left : Source s (dataPtr q.v+64) (encode 8 (FlatDefaultRule.source b-net b))
  right : Source s (dataPtr q.w+64) (encode 8 (custody b+net b))
  funded : Source s (dataPtr q.i+76) (encode 8 (funded b-net b))
  gross : Source s (dataPtr q.j+124) (encode 8 (gross b))
  journal : Source s (dataPtr q.j+196) (advance b.j 196)

theorem encoded {xs : Bytes} (im : Source s p xs) (i k : Nat) (fit : i+k ≤ xs.length)
    {x : Nat} (read : Wire.read xs i k = x) (pos : 0 < k := by decide) :
    Source s (p+UInt64.ofNat i) (encode k x) := by
  rw [← FlatDefaultRead.decode read fit]
  exact im.part i k fit pos

theorem stored {x : Key} (h : Address.Stored s p x) : Source s p (asBytes x) := ⟨h.bytes,h.above⟩

theorem ready (im : Data s q msg b) (w : Width b) (sp : Space q b)
    (h : Rows s t u q b changed) (g : Balances b (result b)) (a : Journal b (result b)) :
    Sources u q b := by
  have xip : Source u (dataPtr q.ip) (result b).ip.raw.data := h.source 5 im.ip
  have lip : (result b).ip.raw.data.length = b.ip.raw.data.length := (h.get 5 (by decide)).2
  have xr : Source u (dataPtr q.r) (result b).r.raw.data := h.source 7 im.r
  have lr : (result b).r.raw.data.length = b.r.raw.data.length := (h.get 7 (by decide)).2
  have xj : Source u (dataPtr q.j) (result b).j.raw.data := h.source 16 im.j
  have lj : (result b).j.raw.data.length = b.j.raw.data.length := (h.get 16 (by decide)).2
  have xpool : Source u (dataPtr q.pool) (result b).pool.raw.data := h.source 15 im.pool
  have lpool : (result b).pool.raw.data.length = b.pool.raw.data.length := (h.get 15 (by decide)).2
  have xv : Source u (dataPtr q.v) (result b).v.raw.data := h.source 11 im.v
  have lv : (result b).v.raw.data.length = b.v.raw.data.length := (h.get 11 (by decide)).2
  have xw : Source u (dataPtr q.w) (result b).w.raw.data := h.source 14 im.w
  have lw : (result b).w.raw.data.length = b.w.raw.data.length := (h.get 14 (by decide)).2
  have xi : Source u (dataPtr q.i) (result b).i.raw.data := h.source 8 im.i
  have li : (result b).i.raw.data.length = b.i.raw.data.length := (h.get 8 (by decide)).2
  have market : Source u (dataPtr q.m) b.m.raw.data := h.frame.original sp 1 im.m
  have gen := encoded xip 129 8 (by rw [lip];have := w.ip;omega) g.generation
  rw [← FlatDefaultRead.decode (rfl : Wire.read b.ip.raw.data 129 8 = _) (by have := w.ip;omega)] at gen
  refine ⟨stored (h.frame.key sp 0 im.d),market.part 42 4 (by have := w.m;omega),
    h.frame.original sp 3 im.risk,gen,stored (h.frame.key sp 5 im.ip),?_,?_,
    stored (h.frame.key sp 11 im.v),stored (h.frame.key sp 14 im.w),?_,?_,?_,?_,?_,?_,?_⟩
  · exact encoded xr 108 8 (by rw [lr];have := w.r;omega) g.account
  · exact encoded xj 116 8 (by rw [lj];have := w.j;omega) a.epoch
  · exact encoded xj 132 16 (by rw [lj];have := w.j;omega) a.pending
  · exact encoded xpool 48 16 (by rw [lpool];have := w.pool;omega) g.pooled
  · exact encoded xv 64 8 (by rw [lv];have := w.v;omega) g.source
  · exact encoded xw 64 8 (by rw [lw];have := w.w;omega) g.vault
  · exact encoded xi 76 8 (by rw [li];have := w.i;omega) g.fund
  · exact encoded xj 124 8 (by rw [lj];have := w.j;omega) a.charge
  · exact encoded xj 196 8 (by rw [lj];have := w.j;omega) a.sequence

end Program.FlatDefaultEventInput
