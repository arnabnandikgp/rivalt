import FlatDefaultSeedsTable
import FlatDefaultData
import FlatDefaultSpace
import SweepFeesSigner

namespace Program.FlatDefaultPackets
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
open CashPacket (Views Packet Staged layout invoke)
open LeanSVM.Verify.CpiInvokeAuto
open GovernInput (Frame keyAfter)
open FlatDefaultData (Data Width)
open FlatDefaultSpace (Space)
open FundBuffer (Source)
variable {x : Ptr}

abbrev forward (q : Slots) : Views := ⟨q.tok,q.v,q.mint,q.w,q.a⟩
abbrev reverse (q : Slots) : Views := ⟨q.tok,q.w,q.mint,q.v,q.x⟩

def returnPayment (q : Slots) (b : Bundle) :=
  Cash.pay q.tok q.w q.mint q.v q.x (UInt64.ofNat (refund b)) (dataPtr q.d)

structure Sent (s u : SvmState) (x : Ptr) (view : Views) (call : CashEntry.Call)
    (g : Ptr) (op : SolanaM Unit) (staged : SvmState) (signed : SvmState → Prop) : Prop where
  opEq : op s = invoke x g 1 u
  dispatch : Staged staged u view call.amount g 1 x
  packet : Packet staged u view call.amount g 1 x
  signer : signed u
  matchCall : ∀ z : SvmState,
    CashCall.Matches (cpiCallOf u.mem z.mem ((layout view x g 1).call.inv u)) call

abbrev Draw (s u : SvmState) (x : Ptr) (q : Slots) (b : Bundle) :=
  Sent s u x (forward q) (pay b) (FlatDefaultSeedsTable.group s)
    (FlatDefaultSeedsTable.payout q b) (FlatDefaultSeedsTable.stage s q)
    (fun u => FlatDefaultSeedsTable.Signer u (FlatDefaultSeedsTable.group s) b)

abbrev Refund (s u : SvmState) (x : Ptr) (q : Slots) (b : Bundle) :=
  Sent s u x (reverse q) (repay b) (CashSigner.group s)
    (returnPayment q b) (CashSigner.stage s (dataPtr q.d))
    (fun u => CashVaultSigner.Signer u (CashSigner.group s) b.d.raw)

theorem forwardLive (sp : Space q b) :
    ∀ a ∈ CashPacket.views (forward q), AccWindow a := by
  intro a h
  simp only [CashPacket.views,List.mem_cons,List.not_mem_nil,or_false] at h
  rcases h with rfl|rfl|rfl|rfl
  · exact sp.window 11 (by decide)
  · exact sp.window 9 (by decide)
  · exact sp.window 14 (by decide)
  · exact sp.window 10 (by decide)

theorem reverseLive (sp : Space q b) :
    ∀ a ∈ CashPacket.views (reverse q), AccWindow a := by
  intro a h
  simp only [CashPacket.views,List.mem_cons,List.not_mem_nil,or_false] at h
  rcases h with rfl|rfl|rfl|rfl
  · exact sp.window 14 (by decide)
  · exact sp.window 9 (by decide)
  · exact sp.window 11 (by decide)
  · exact sp.window 13 (by decide)

theorem issue (im : Data s q msg b) (w : Width b) (sp : Space q b)
    (room : 416 < s.stackSp.toNat) (hi : s.stackSp.toNat ≤ STACK_MEM_HI.toNat) :
    ∃ x u, Draw s u x q b := by
  have fr := FlatDefaultSeedsTable.frame (s:=s) (by omega) q
  have level := fr.level
  have x := im.later fr
  obtain ⟨ptr,u,step,packet,built⟩ := CashPacket.prepare
    (s:=FlatDefaultSeedsTable.stage s q) (a:=forward q)
    (UInt64.ofNat (draw b)) (FlatDefaultSeedsTable.group s) 1 (by omega) (by omega) (forwardLive sp)
  have keys : CashCall.Addresses (FlatDefaultSeedsTable.stage s q) (forward q) (pay b) :=
    ⟨x.tok.key,x.v.key,x.mint.key,x.w.key,x.a.key,rfl⟩
  exact ⟨ptr,u,(FlatDefaultSeedsTable.staged s q b).trans step,built,packet,
    FlatDefaultSeedsTable.table (s:=s) (q:=q) (b:=b) (by omega) ⟨im.m.bytes,im.m.above⟩
      ⟨im.i.bytes,im.i.above⟩ w.m w.i packet.record.above,CashCall.decoded packet keys rfl⟩

structure RefundInput (s : SvmState) (q : Slots) (b : Bundle) : Prop where
  domain : Source s (dataPtr q.d) b.d.raw.data
  keys : CashCall.Addresses s (reverse q) (repay b)

theorem refundIssued (im : RefundInput s q b) (w : Width b) (sp : Space q b)
    (room : 440 < s.stackSp.toNat) (hi : s.stackSp.toNat ≤ STACK_MEM_HI.toNat) :
    ∃ x u, Refund s u x q b := by
  have fr := CashSigner.frame (s:=s) (by omega) (dataPtr q.d)
  have level := fr.level
  obtain ⟨x,u,step,packet,built⟩ := CashPacket.prepare (s := CashSigner.stage s (dataPtr q.d))
    (a:=reverse q) (UInt64.ofNat (refund b)) (CashSigner.group s) 1 (by omega) (by omega)
    (reverseLive sp)
  have addr : CashCall.Addresses (CashSigner.stage s (dataPtr q.d)) (reverse q) (repay b) :=
    ⟨keyAfter im.keys.token fr,keyAfter im.keys.source fr,keyAfter im.keys.mint fr,
      keyAfter im.keys.dest fr,keyAfter im.keys.owner fr,rfl⟩
  have op : returnPayment q b s = Cash.issue q.tok q.w q.mint q.v q.x (UInt64.ofNat (refund b))
      (CashSigner.group s) 1 (CashSigner.stage s (dataPtr q.d)) :=
    CashSigner.pay s (SweepFeesSigner.keys q.cash) _
  exact ⟨x,u,op.trans step,built,packet,SweepFeesSigner.signer (by omega)
    im.domain w.d packet.record.above,CashCall.decoded packet addr rfl⟩

end Program.FlatDefaultPackets
