import CollectFirstSet

namespace Program.CollectPayEnd
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open CollectDistribution CollectCharge CollectSerialized CollectProgress CollectPair CollectMask CollectView CollectBits CollectWitness
open CollectPrefix CollectRows CollectBudgetPass CollectBefore

/-! Match a complete source sweep and finish check with the host
loop and account-set check. The inputs of reached rows remain explicit. -/
def start (b : Book) := CollectSeries.initial b.m b.xs

def hostRun (b : Book) (rows : List Row) (payments : List Collection) :=
  CollectSeries.sweep b.e.runtime b.dir b.c (start b) 0 rows payments

def program (s : SvmState) (b : Book) (l : Ptr) (rows : List Row) :=
  CollectSweep.applyAll s b.ctx b.p (b.ctx+160) l 0 rows.length

structure Plan (b : Book) (base s : SvmState) (l amount : Ptr) (rows : List Row)
    (a : Int) (payments : List Collection) (f : Custody.State) : Prop where
  init : Initial b base (positions b)
  ok : Allowed b (positions b) amount rows a payments
  mem : Memory b base s (positions b) rows
  ready : CollectSweep.Ready b.ctx b.p l b.e b.dir b.c f (debt rows).toNat s (start b)
    (b.ctx+160) 0 0 rows

variable {b : Book} {base s t : SvmState} {rows : List Row} {amount l : Ptr}
    {f : Custody.State} {a : Int} {payments : List Collection} {out : Cross.Stage}

theorem hostEq (h : Plan b base s l amount rows a payments f) :
    hostRun b rows payments = CollectSeries.run b.e b.dir b.c (start b) 0 (debt rows).toNat 0 rows := by
  obtain ⟨_,_,_,_,_,_,_,_,eq⟩ := Portfolio.admission.mp h.ok.2
  rw [hostRun,eq,collections,CollectSeries.run,Int.toNat_of_nonneg (nonnegative rows)]
  rfl

theorem sweep (h : Plan b base s l amount rows a payments f) :
    (∃ t, program s b l rows = .ok () t) ↔ ∃ out, hostRun b rows payments = some out := by
  rw [hostEq h]
  exact CollectSweep.success h.ready

theorem finished (h : Plan b base s l amount rows a payments f)
    (op : program s b l rows = .ok () t) (ok : hostRun b rows payments = some out) (u : SvmState) :
    Collect.finish b.ctx t = .ok () u ↔ Cross.accountSet b.xs out.used = true ∧ u = t := by
  have init := h.init
  have reg := CollectFirstSet.register init (prefixOf h.ok) h.mem
  have size := h.ok.1.size
  have cap := init.cap
  have lim := init.limit
  have pos : (b.ctx+160).toNat = b.ctx.toNat+160 :=
    u64_add_ofNat_toNat_noWrap (k := 160) (by omega)
  rw [hostEq h] at ok
  exact CollectRegister.finish reg (by omega) (by omega) h.mem.site.view.cap
    h.mem.site.view.distinct h.ready op ok u

theorem effects (h : Plan b base s l amount rows a payments f)
    (op : program s b l rows = .ok () t) (ok : hostRun b rows payments = some out) :
    Progress s t (start b) out ∧ BytesAt t b.p out.margin.data ∧ out.margin.data.length = 1698 := by
  rw [hostEq h] at ok
  obtain ⟨prog,im⟩ := CollectSweep.receipt h.ready h.mem.site.margin op ok
  exact ⟨prog,im,(CollectFirstSet.size h.ready op ok).trans h.mem.site.size⟩

end Program.CollectPayEnd
