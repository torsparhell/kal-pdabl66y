import brev from './brev';
import budsjett from './budsjett';
import formue from './formue';
import gjoremal from './gjoremal';
import husarbeid from './husarbeid';
import jobb from './jobb';
import kalender from './kalender';
import klokke from './klokke';
import prikkalender from './prikkalender';
import sparemal from './sparemal';
import type { FlisType } from './typer';
import vaer from './vaer';

/** Flisene som fantes i Swift fra før (samme navn på `type`), tegnet i React Native */
export const KJENTE1: FlisType[] = [klokke, vaer, gjoremal, husarbeid, kalender, prikkalender, jobb, brev, sparemal, formue, budsjett];
export default KJENTE1;
