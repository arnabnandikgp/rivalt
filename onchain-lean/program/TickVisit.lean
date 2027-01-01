import TickAddress

namespace Program.TickVisit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage Governance
open CollectLookup CollectTable CollectView TickSelect TickAddress TickLocationImage

/-! Both release lookups use the same table. A second visit to the
same page is allowed. Its bit is still the same bit. -/
structure Inputs (s : SvmState) (ctx rec member : Ptr) (e : Env) (r l : Raw)
    (loc : Venue.Tick.Location) (xs : List Raw) (used : List Key) (k : Key) : Prop where
  view : View s ctx xs used
  room : 128 ≤ s.stackSp.toNat
  id : Address.Stored (input s) (s.readU64 ctx) e.runtime.clearing
  recData : BytesAt s rec r.data
  recHigh : 0x400000000 ≤ rec.toNat
  recSize : r.data.length = 124
  market : field r 75 4 = field l 42 4
  data : BytesAt s member (locationBytes loc)
  high : ctx.toNat+40 ≤ member.toNat
  signed : -(2^63) ≤ loc.page ∧ loc.page < 2^63
  key : Address.result (search s ctx rec member) (buffer s+88) = some k
  bump : ∀ t, search s ctx rec member = .ok 0 t →
    e.derive (TickHeader.seeds l (read r.data 79 2) loc) = some (k,t.readU8 (buffer s+120))

variable {s t : SvmState} {ctx rec member : Ptr} {e : Env} {r l a : Raw}
    {loc : Venue.Tick.Location} {xs : List Raw} {used : List Key} {k : Key}
    (h : Inputs s ctx rec member e r l loc xs used k)

include h in
theorem missing (absent : RiskWire.lookup xs k = none) :
    ∃ t, Tick.page ctx rec member s = .err 6022 t ∧ GovernInput.Frame s t 128 := by
  have hi := h.view.hi
  obtain ⟨t,op,fr,key,_⟩ := returned h.room h.view.lo (by omega) h.key
  have v := advance h.view fr
  have res := TickSelect.page op
    (show Readable t ctx _ xs k from ⟨key,entries v.tab,v.size,v.cap,by omega⟩)
  rw [absent] at res
  exact ⟨_,res,fr⟩

/-- The address is the actual cursor reached in the remaining table after
the page derivation. This lets serialized callers prove the address bound
from the selected slot alone. -/
def Selected (s : SvmState) (ctx : Ptr) (xs : List Raw) (a : Raw) (acc : Ptr) :=
  ∃ (i : Ptr) (t : SvmState), xs[i.toNat]? = some a ∧ GovernInput.Frame s t 128 ∧
    Input.skipAccounts (t.readU64 (ctx+152)) i t = .ok acc t

include h in
theorem foundAt (sel : RiskWire.lookup xs k = some a) (sz : a.data.length = 4393)
    (window : ∀ acc, Selected s ctx xs a acc → GovernInput.Image (input s) acc a → acc.toNat+4481 < 2^64) :
    ∃ acc u, Selected s ctx xs a acc ∧ GovernInput.Image (input u) acc a ∧ View u ctx xs (k :: used) ∧
      Effect s u ctx 128 ∧
      ∀ dest t, Tick.page ctx rec member s = .ok dest t ↔
        TickHeader.accepts e a l (read r.data 79 2) loc ∧ dest = AccountView.dataPtr acc ∧ t = u := by
  have hi := h.view.hi
  have lo := h.view.lo
  obtain ⟨t,op,fr,key,resp⟩ := returned h.room lo (by omega) h.key
  have v := advance h.view fr
  have res := TickSelect.page op
    (show Readable t ctx _ xs k from ⟨key,entries v.tab,v.size,v.cap,by omega⟩)
  rw [sel] at res
  obtain ⟨i,addr,_,item,_,skip,applyHeader,bits⟩ := res
  obtain ⟨acc,run,im⟩ := CollectTable.read v.tab item
  rw [skip] at run
  cases run
  let u := mark t ctx i
  have step : Effect t u ctx 0 := marked v i
  have all : Effect s u ctx 128 := chain (same fr ctx) step
  have post := moved (step.above v.lo v.hi) im
  have prior := moved (t := s) (fun j high => ((same fr ctx).above lo hi j high).symm) im
  have ref := RiskWire.lookup_bound sel
  have next : View u ctx xs (k :: used) := by
    apply transport v step
    · rw [← ref.2]
      exact CollectTracked.add v.distinct v.tracked item bits
    · intro n hn
      rcases List.mem_cons.mp hn with rfl | old
      · exact ⟨a,ref⟩
      · exact v.known n old
  have upper := next.hi
  have below := next.lo
  have pos := h.high
  have top := h.recHigh
  have bump := h.bump t resp
  have equal : u.readU8 (buffer s+120) = t.readU8 (buffer s+120) := by
    have d := depth h.room
    have p : (buffer s+120).toNat = (buffer s).toNat+120 :=
      u64_add_ofNat_toNat_noWrap (k := 120) (by omega)
    have q : (ctx+32).toNat = ctx.toNat+32 := u64_add_ofNat_toNat_noWrap (k := 32) (by omega)
    exact MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)
  have view : TickHeader.View u rec member (buffer s) (s.readU64 ctx) addr e a r l loc :=
    ⟨image post (by omega),CollectState.high h.view all h.id,
      FundEvent.move h.recData (fun j ge _ => all.above lo hi j (by omega)),
      FundEvent.move h.data (fun j ge _ => all.keep j (by omega) (.inr (by omega))),
      sz,h.recSize,h.market,by rw [equal,ref.2,bump],h.signed⟩
  have selected : Selected s ctx xs a addr := ⟨i,t,item,fr,skip⟩
  refine ⟨addr,u,selected,post,next,all,?_⟩
  intro dest z
  rw [applyHeader (window addr selected prior)]
  exact TickHeader.checked view _

include h in
theorem found (sel : RiskWire.lookup xs k = some a) (sz : a.data.length = 4393)
    (window : ∀ acc, GovernInput.Image (input s) acc a → acc.toNat+4481 < 2^64) :
    ∃ acc u, GovernInput.Image (input u) acc a ∧ View u ctx xs (k :: used) ∧
      Effect s u ctx 128 ∧
      ∀ dest t, Tick.page ctx rec member s = .ok dest t ↔
        TickHeader.accepts e a l (read r.data 79 2) loc ∧ dest = AccountView.dataPtr acc ∧ t = u := by
  obtain ⟨acc,u,_,post⟩ := foundAt h sel sz (fun acc _ => window acc)
  exact ⟨acc,u,post⟩

theorem generation {u : SvmState} (fr : Effect s u ctx 128)
    (lo : s.stackSp.toNat ≤ ctx.toNat) (hi : ctx.toNat+432 ≤ 2^64) :
    u.readU64 (ctx+240+19) = s.readU64 (ctx+240+19) := by
  have x : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k := 240) (by omega)
  have y : (ctx+240+19).toNat = (ctx+240).toNat+19 :=
    u64_add_ofNat_toNat_noWrap (k := 19) (by omega)
  exact MemBytes.readU64_of_mem_eq (by omega) (fun j ge _ => fr.keep j (by omega) (.inr (by omega)))

end Program.TickVisit
