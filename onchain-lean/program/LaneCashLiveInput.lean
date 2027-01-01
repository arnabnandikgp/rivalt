import LaneCashLivePair

namespace Program.LaneCashLiveInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashPlan (Plan journal)
open Governance (Env)
open LaneCashDestination (location licensed)
open LaneCashIdle (inactive)
open LaneCashPageRule (Envelope)
open CollectPoolLocator (Layout)
open LaneCashLivePrior (Live)
open LaneCashPageJournal (start)
open LaneCashLiveDirectory (Assigned Apart)
open LaneCashPageTrace (Range)
open CollectTable (input)
open LaneCashNewFrame (Effect)
open LaneCashCellTrace (envelope)
open LaneCashProvision (Original)
open LaneCashWindow (Window)
open LaneCashReady (Ready)
open LaneCashMemberStart (Start)
open LaneCashOldVisit (Response)
variable {s t u v z : SvmState} {ctx ip r layout p m : Ptr} {a : Accounts} {rows : List Raw}
    {e : Env} {raw pool : Raw} {k dest : Key} {l : Venue.Tick.Location} {D : Layout} {plan : Plan}
    {req : Request} {env : FirmRule.Env} {keyPtr : Ptr}

def Tail (D : Layout) (rows : List Raw) (ip pid : Ptr) :=
  ip.toNat+157 ≤ pid.toNat ∧
  ∀ raw ∈ rows, (D.ptr raw.account.key).toNat+raw.data.length ≤ pid.toNat

structure Input (D : Layout) (z s t : SvmState) (ctx m ip r keyPtr layout : Ptr) (a : Accounts)
    (rows : List Raw) (plan : Plan) (req : Request) (e : Env) (env : FirmRule.Env) (k : Key) : Prop where
  orig : Original D s ctx m ip r keyPtr a
  dir : LaneCashWire.directory env a
  live : Live D z s ctx ip a e rows k
  active : ¬inactive a
  ok : LaneCashPlan.plan e a rows req = some plan
  window : Window D rows
  ready : Ready D s t ctx m ip a rows plan [k] req.into
  room : 1728 ≤ s.stackSp.toNat
  layoutData : BytesAt s layout a.layout.data
  size : a.layout.data.length = 64
  left : ip.toNat+157 ≤ layout.toNat
  right : layout.toNat+64 ≤ r.toNat
  pid : Address.Stored (input s) (s.readU64 ctx) e.runtime.clearing
  tail : Tail D rows ip (s.readU64 ctx)
  envelope : Envelope e a rows
  assigned : Assigned e a rows
  apart : Apart D
  call : licensed a = true → ∀ u,
    TickAfter.make ctx ip (t.readU64 (ip+45)) (t.readU64 (layout+46)) t = .ok () u →
    ∃ dest, Response u ctx r (ctx+328) e a (location a plan) dest ∧
      Range u (journal plan rows) dest

theorem beyond (ok : LaneCashPlan.plan e a rows req = some plan)
    (tail : Tail D rows ip p) (j : Ptr) (above : p.toNat ≤ j.toNat) :
    LaneCashBank.outside D plan j := by
  unfold LaneCashBank.outside
  by_cases zero : plan.credit = 0
  · rw [(LaneCashEffects.unpaid ok zero).1];trivial
  obtain ⟨_,l,pool,y,load,paid,_⟩ := LaneCashEffects.required ok (Nat.pos_of_ne_zero zero)
  obtain ⟨one,two⟩ := LaneCashRetained.present load
  have u := tail.2 _ one
  have v := tail.2 _ two
  obtain ⟨lenL,lenP⟩ := LaneCashPageJournal.sizes load
  rw [paid]
  exact ⟨Or.inr (by dsimp;omega),Or.inr (by dsimp;omega),Or.inr (by dsimp;omega)⟩

variable (h : Input D z s t ctx m ip r keyPtr layout a rows plan req e env k)
include h

theorem pid (fr : TickMemberFrame.Frame t u (ctx+328) 96) :
    Address.Stored (input u) (u.readU64 ctx) e.runtime.clearing := by
  obtain ⟨hi,start,mid,key,last,endAt⟩ := h.orig.bounds
  have lo := h.orig.below
  have pos : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k:=328) (by omega)
  have dep := h.ready.level
  have fixed : u.readU64 ctx = s.readU64 ctx := by
    apply MemBytes.readU64_of_mem_eq (by omega)
    intro j ge lt
    exact (fr.keep j (by omega) (by omega)).trans (h.ready.keep j (by omega) (by omega)
      (by omega) (by omega) (by omega) (by omega) (by omega) (by omega)
      (LaneCashRetained.away h.ok h.window (by omega)))
  rw [fixed]
  have bound := h.tail.1
  refine ⟨h.pid.above,FundEvent.move h.pid.bytes ?_⟩
  intro j ge _
  exact (fr.keep j (by omega) (by omega)).trans (h.ready.keep j (by omega) (by omega)
    (by omega) (by omega) (by omega) (by omega) (by omega) (by omega)
    (beyond h.ok h.tail j ge))

theorem start : Start t ctx ip (t.readU64 (layout+46)) a plan :=
  LaneCashMemberStart.start h.orig h.live.valid h.ok h.ready
    (LaneCashRetained.widthWord h.orig h.ok h.window h.ready h.layoutData h.size h.left h.right)
    (Nat.le_trans (by decide) h.room)

theorem budget (fr : TickMemberFrame.Frame t u (ctx+328) 96) :
    832 ≤ u.stackSp.toNat := by
  have room := h.room
  have cost := LaneCashMemberStart.budget a plan req.into
  have spent := h.ready.level
  have level := fr.level
  omega

theorem layoutAt (fr : TickMemberFrame.Frame t u (ctx+328) 96) :
    BytesAt u layout a.layout.data := by
  obtain ⟨hi,start,mid,key,last,endAt⟩ := h.orig.bounds
  have lo := h.orig.below
  have left := h.left
  have right := h.right
  have len := h.size
  have pos : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k:=328) (by omega)
  have dep := h.ready.level
  exact FundEvent.move h.layoutData (fun j ge lt => (fr.keep j (by omega) (by omega)).trans
    (LaneCashRetained.preserved h.orig h.ok h.window h.ready j (by omega) (by omega)))

theorem limit (fr : TickMemberFrame.Frame t u (ctx+328) 96)
    (eff : Effect u v ctx) : v.readU64 (layout+56) = u.readU64 (layout+56) := by
  obtain ⟨hi,start,mid,key,last,_⟩ := h.orig.bounds
  have left := h.left
  have right := h.right
  have endAt := r.toNat_lt
  have pos : (layout+56).toNat = layout.toNat+56 := u64_add_ofNat_toNat_noWrap (k:=56) (by omega)
  have lo := h.ready.bank.view.lo
  have dep := fr.level
  exact MemBytes.readU64_of_mem_eq (by omega) (fun j ge _ => eff.keep j (by omega) (by omega) (by omega))

end Program.LaneCashLiveInput
