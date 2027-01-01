import CohortCloseEventInput

namespace Program.CohortCloseEventHistory
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open OrderRule (Row)
open AccountView (keyPtr dataPtr)
open FundBuffer (Prefix headerBytes)
open Governance (field)
open AdlPermitRule (address)
open FlatDefaultEventInput (stored)
variable {s t u : SvmState} {r pool p : Ptr} {a b e : Row}
open CohortCloseEventInput

def initial (p : Ptr) (a : Row) :=
  headerBytes p 373 0x4ab0497a47c05fd6 ++ field a.raw 10 36 ++ address a ++ field a.raw 46 60

def start (r p : Ptr) : SolanaM Unit := do
  let e := p+16
  memcpy (e+9) (dataPtr r+10) 36
  memcpy (e+45) (keyPtr r) 32
  memcpy (e+77) (dataPtr r+46) 60

def bump (p off src i : Ptr) : SolanaM Unit := do
  storeU64 (p+16) off ((← loadU64 src i)+1)

def history (p : Ptr) (a b : Row) :=
  initial p a ++ next a 218 ++ field a.raw 106 32 ++ field a.raw 226 16 ++ field a.raw 214 4 ++
  field a.raw 258 24 ++ field a.raw 154 32 ++ field a.raw 338 16 ++ field a.raw 306 32 ++
  field a.raw 298 8 ++ field b.raw 48 16

def fields (r pool p : Ptr) : SolanaM Unit := do
  let e := p+16
  let src := dataPtr r
  bump p 137 src 218
  memcpy (e+145) (src+106) 32
  memcpy (e+177) (src+226) 16
  memcpy (e+193) (src+214) 4
  memcpy (e+197) (src+258) 24
  memcpy (e+221) (src+154) 32
  memcpy (e+253) (src+338) 16
  memcpy (e+269) (src+306) 32
  memcpy (e+301) (src+298) 8
  memcpy (e+309) (pool+48) 16

variable (src : Takeover s r pool a b)
include src

theorem first (h : Prefix 392 s t p (headerBytes p 373 0x4ab0497a47c05fd6) 9) :
    ∃ u, start r p t = .ok () u ∧ Prefix 392 s u p (initial p a) 137 := by
  have sz := src.width
  obtain ⟨_,o1,c⟩ := h.field src.receipt 10 36 (by omega)
  obtain ⟨_,o2,d⟩ := c.copy (stored src.id) 32 (width ..)
  obtain ⟨u,o3,f⟩ := d.field src.receipt 46 60 (by omega)
  refine ⟨u,?_,f⟩
  rw [start]
  refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
  exact o3

theorem copied (h : Prefix 392 s t p (initial p a) 137) :
    ∃ u, fields r pool p t = .ok () u ∧ Prefix 392 s u p (history p a b) 325 := by
  have sz := src.width
  obtain ⟨_,o1,h1⟩ := incr h src.receipt 218 (by omega)
  obtain ⟨_,o2,h2⟩ := h1.field src.receipt 106 32 (by omega)
  obtain ⟨_,o3,h3⟩ := h2.field src.receipt 226 16 (by omega)
  obtain ⟨_,o4,h4⟩ := h3.field src.receipt 214 4 (by omega)
  obtain ⟨_,o5,h5⟩ := h4.field src.receipt 258 24 (by omega)
  obtain ⟨_,o6,h6⟩ := h5.field src.receipt 154 32 (by omega)
  obtain ⟨_,o7,h7⟩ := h6.field src.receipt 338 16 sz
  obtain ⟨_,o8,h8⟩ := h7.field src.receipt 306 32 (by omega)
  obtain ⟨_,o9,h9⟩ := h8.field src.receipt 298 8 (by omega)
  obtain ⟨u,o10,last⟩ := h9.field src.settlement 48 16 src.poolWidth
  refine ⟨u,?_,last⟩
  rw [fields]
  refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o4,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o5,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o6,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o7,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o8,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o9,?_⟩
  exact o10

end Program.CohortCloseEventHistory
